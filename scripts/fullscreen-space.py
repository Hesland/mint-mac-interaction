#!/usr/bin/env python3
# 实验性 X11 全屏独立工作区；依赖 python-xlib 0.33，仅通过 X 事件驱动。
# 风险：Muffin 可忽略/延迟 EWMH 请求，多屏、应用自行搬窗或并发全屏可能争夺焦点。
# 不创建工作区，目标索引只限前四个；内存记录在服务退出后丢失，停用前请退出全屏。
# 启动时已全屏的窗口不接管；--dry-run 仅记录计划，不发送移动/切换请求。
import argparse
import sys

from Xlib import X, display, protocol


def log(message):
    print(f"[mac-fullscreen-space] {message}", file=sys.stderr, flush=True)


class FullscreenSpaces:
    def __init__(self, connection, dry_run):
        self.connection = connection
        self.root = connection.screen().root
        self.dry_run = dry_run
        self.atoms = {
            name: connection.intern_atom(name)
            for name in (
                "_NET_CLIENT_LIST", "_NET_WM_STATE", "_NET_WM_STATE_FULLSCREEN", "_NET_WM_STATE_STICKY",
                "_NET_WM_DESKTOP", "_NET_CURRENT_DESKTOP", "_NET_NUMBER_OF_DESKTOPS",
                "_NET_WM_WINDOW_TYPE", "_NET_WM_WINDOW_TYPE_DESKTOP",
                "_NET_WM_WINDOW_TYPE_DOCK", "_NET_WM_WINDOW_TYPE_DIALOG",
                "_NET_WM_WINDOW_TYPE_SPLASH",
            )
        }
        self.clients = {}
        self.fullscreen = {}
        self.spaces = {}  # window id -> (original desktop, dedicated desktop)

    def values(self, window, name):
        prop = window.get_full_property(self.atoms[name], X.AnyPropertyType)
        return [] if prop is None else list(prop.value)

    def desktop(self, window):
        values = self.values(window, "_NET_WM_DESKTOP")
        return int(values[0]) if values else None

    def count(self):
        values = self.values(self.root, "_NET_NUMBER_OF_DESKTOPS")
        return int(values[0]) if values else 0

    def is_fullscreen(self, window):
        return self.atoms["_NET_WM_STATE_FULLSCREEN"] in self.values(window, "_NET_WM_STATE")

    def is_sticky(self, window):
        return (self.desktop(window) == 0xffffffff
                or self.atoms["_NET_WM_STATE_STICKY"] in self.values(window, "_NET_WM_STATE"))

    def has_type(self, window, names):
        types = self.values(window, "_NET_WM_WINDOW_TYPE")
        return any(self.atoms["_NET_WM_WINDOW_TYPE_" + name] in types for name in names)

    def request(self, window, name, values):
        if self.dry_run:
            return
        event = protocol.event.ClientMessage(
            window=window, client_type=self.atoms[name],
            data=(32, values + [0] * (5 - len(values))),
        )
        self.root.send_event(
            event, event_mask=X.SubstructureRedirectMask | X.SubstructureNotifyMask,
        )

    def move(self, window, desktop):
        self.request(window, "_NET_WM_DESKTOP", [desktop, 2])

    def switch(self, desktop):
        self.request(self.root, "_NET_CURRENT_DESKTOP", [desktop, X.CurrentTime])

    def release(self, wid, destroyed=False):
        saved = self.spaces.pop(wid, None)
        if saved is None:
            return
        original, _ = saved
        if original >= self.count():
            log(f"窗口 {wid:#x} 原工作区已不存在，跳过返回")
            return
        log(f"{'[演练] ' if self.dry_run else ''}窗口 {wid:#x} 返回工作区 {original + 1}"
            + ("（窗口已销毁，仅切换工作区）" if destroyed else ""))
        # 先切换，避免销毁竞态导致窗口移动失败时无法返回工作区。
        self.switch(original)
        if not destroyed:
            self.move(self.clients[wid], original)

    def gain(self, wid):
        if wid in self.spaces:
            return
        window = self.clients[wid]
        if self.is_sticky(window) or self.has_type(window, ("DIALOG", "SPLASH", "DESKTOP", "DOCK")):
            return
        original = self.desktop(window)
        count = self.count()
        if original is None or not 0 <= original < count:
            return  # 包括 sticky (0xffffffff)。
        occupied = set()
        for other_id, other in self.clients.items():
            if other_id == wid or self.is_sticky(other) or self.has_type(other, ("DESKTOP", "DOCK")):
                continue
            desktop = self.desktop(other)
            if desktop is not None and 0 <= desktop < count:
                occupied.add(desktop)
        if original not in occupied:
            return  # 本来就独占工作区，无须搬动。
        reserved = {dedicated for _, dedicated in self.spaces.values()}
        target = next((index for index in range(min(count, 4))
                       if index not in occupied and index not in reserved and index != original), None)
        if target is None:
            return
        self.spaces[wid] = (original, target)
        log(f"{'[演练] ' if self.dry_run else ''}窗口 {wid:#x}: 工作区 {original + 1} -> {target + 1}")
        self.move(window, target)
        self.switch(target)

    def sync_clients(self, initial=False):
        ids = set(self.values(self.root, "_NET_CLIENT_LIST"))
        for wid in set(self.clients) - ids:
            self.release(wid, destroyed=True)
            self.clients.pop(wid, None)
            self.fullscreen.pop(wid, None)
        for wid in ids - set(self.clients):
            window = self.connection.create_resource_object("window", wid)
            window.change_attributes(event_mask=X.PropertyChangeMask | X.StructureNotifyMask)
            current = self.is_fullscreen(window)
            self.clients[wid] = window
            self.fullscreen[wid] = current
            if current and not initial:
                self.gain(wid)

    def handle(self, event):
        if event.type == X.PropertyNotify:
            if event.window.id == self.root.id and event.atom == self.atoms["_NET_CLIENT_LIST"]:
                self.sync_clients()
            elif event.window.id in self.clients and event.atom == self.atoms["_NET_WM_STATE"]:
                wid = event.window.id
                current = self.is_fullscreen(self.clients[wid])
                previous = self.fullscreen[wid]
                self.fullscreen[wid] = current
                if current and not previous:
                    self.gain(wid)
                elif previous and not current:
                    self.release(wid)
        elif event.type == X.DestroyNotify:
            wid = event.window.id
            self.release(wid, destroyed=True)
            self.clients.pop(wid, None)
            self.fullscreen.pop(wid, None)

    def guarded(self, handler, *args):
        # 所有事件处理共用异常边界；窗口消失等 X 错误不会导致服务反复退出。
        try:
            handler(*args)
            self.connection.flush()
        except Exception as exc:
            log(f"处理事件失败，等待后续事件: {exc}")

    def run(self):
        self.root.change_attributes(event_mask=X.PropertyChangeMask)
        self.guarded(self.sync_clients, True)
        log("已监听 X11 窗口事件" + ("（演练，不搬动窗口）" if self.dry_run else ""))
        while True:
            # next_event 阻塞等待 X 事件，无定时器、轮询或 sleep。
            event = self.connection.next_event()
            self.guarded(self.handle, event)


def main():
    parser = argparse.ArgumentParser(description="实验性全屏独立工作区（X11，默认最多四个）")
    parser.add_argument("--dry-run", action="store_true", help="仅打印计划，不移动或切换")
    args = parser.parse_args()
    connection = display.Display()
    connection.set_error_handler(lambda error, request: log(f"X 请求失败: {error}"))
    try:
        FullscreenSpaces(connection, args.dry_run).run()
    finally:
        connection.close()


if __name__ == "__main__":
    main()
