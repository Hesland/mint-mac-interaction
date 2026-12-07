#!/usr/bin/env bash
# 只读扫描 Git 跟踪文件的工作区内容；不输出疑似秘密的具体值。
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

# 文件白名单：许可证版权声明、检查器自身（包含检测规则）。
# 内容白名单：回环地址、RFC 5737 文档地址、example.com/org/net 示例邮箱，
# 以及 fcitx5 原有的两个布尔配置项；不允许整行任意跳过。
name_pattern='hes''land'
ip_pattern='(^|[^[:alnum:]_.])([0-9]{1,3}\.){3}[0-9]{1,3}([^[:alnum:]_.]|$)'
email_pattern='[[:alnum:]_.%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}'
key_pattern='ssh-|BEGIN .* PRIVATE KEY'
secret_pattern='sk-|ghp_|token|password'
home_pattern='/home/[[:alnum:]_.-]+'
hits=0
report() {
  printf '%s:%s: %s\n' "$file" "$number" "$1" >&2
  hits=$((hits+1))
}
while IFS= read -r -d '' file; do
  case "$file" in LICENSE|scripts/check-sensitive.sh) continue ;; esac
  # 删除但尚未暂存的文件不含可扫描内容；读取失败则报错。
  [ -e "$file" ] || continue
  [ -f "$file" ] && [ -r "$file" ] && [ ! -L "$file" ] || {
    printf '%s: 无法安全读取跟踪文件\n' "$file" >&2; exit 2;
  }
  number=0
  while IFS= read -r line || [ -n "$line" ]; do
    number=$((number+1))
    lower="${line,,}"
    [[ "$lower" =~ $name_pattern ]] && report '个人名称' || true
    [[ "$line" =~ $home_pattern ]] && report '硬编码主目录' || true
    [[ "$line" =~ $key_pattern ]] && report 'SSH / 私钥特征' || true
    scan="$lower"
    if [ "$file" = config/fcitx5/config ]; then
      case "$line" in
        AllowInputMethodForPassword=False|ShowPreeditForPassword=False) scan='' ;;
      esac
    fi
    [[ "$scan" =~ $secret_pattern ]] && report '凭据特征' || true
    scan="$line"
    while [[ "$scan" =~ $email_pattern ]]; do
      address="${BASH_REMATCH[0]}"
      case "${address,,}" in
        *@example.com|*@example.org|*@example.net) ;;
        *) report '邮箱' ;;
      esac
      scan="${scan#*"$address"}"
    done
    scan="$line"
    while [[ "$scan" =~ $ip_pattern ]]; do
      match="${BASH_REMATCH[0]}"
      address="${match#[!0-9]}"
      address="${address%[!0-9]}"
      IFS=. read -r a b c d <<< "$address"
      if ((10#$a <= 255 && 10#$b <= 255 && 10#$c <= 255 && 10#$d <= 255)); then
        case "$address" in
          127.0.0.1|192.0.2.*|198.51.100.*|203.0.113.*) ;;
          *) report 'IPv4 地址（私网、公网或其他非白名单地址）' ;;
        esac
      fi
      # 只消费地址本身，保留相邻地址之间的分隔符。
      scan="${scan#*"$address"}"
    done
  done < "$file"
done < <(git ls-files -z)
if [ "$hits" -ne 0 ]; then
  printf '敏感检查失败：%s 项命中。\n' "$hits" >&2
  exit 1
fi
printf '敏感检查通过：零命中。\n'
