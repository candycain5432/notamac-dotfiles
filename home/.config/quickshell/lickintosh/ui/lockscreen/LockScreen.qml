pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.components.glass
import qs.services

Scope {
    id: root

    // Quickshell's WlSessionLock never emits lockedChanged on unlock, so anything bound to
    // lock.locked stayed "locked" after the first unlock. Track the state here instead, where
    // the lock is taken (commitLock) and released (lockContext.onUnlocked).
    readonly property bool locked: root._locked
    property bool _locked: false

    onLockedChanged: {
        if (root.locked) {
            if (root.capturePath !== "") {
                captureTimer.restart()
            }
            root.lockRequested()
        } else {
            lockContext.reset()
            root.unlockRequested()
        }
    }

    signal lockRequested
    signal unlockRequested

    property bool lockPending: false

    property real lockRequestedAt: 0

    property string capturePath: ""

    Timer {
        id: captureTimer
        interval: 2500
        onTriggered: {
            Quickshell.execDetached(["grim", root.capturePath])
            root.capturePath = ""
        }
    }

    function imageIsSettled(img) {
        return img.status === Image.Ready || img.status === Image.Error
    }

    readonly property bool wallpaperPreloadReady: root.imageIsSettled(wallpaperPreloader) && lockContext.wallpaperCacheAttempted
    readonly property bool avatarPreloadReady: lockContext.avatarDetectionDone
        && (lockContext.avatarUrl.toString().length === 0 || root.imageIsSettled(avatarPreloader))
    readonly property bool readyForLock: wallpaperPreloadReady && avatarPreloadReady

    onReadyForLockChanged: {
        if (root.lockPending && root.readyForLock) {
            root.commitLock()
        }
    }

    function lock() {
        root.lockRequestedAt = Date.now()
        root.updateWallpaperTargetSize()

        if (lock.locked || root.lockPending) {
            return
        }
        lockContext.checkFprintAvailable()

        if (root.readyForLock) {
            root.commitLock()
        } else {
            root.lockPending = true
            lockTimeoutTimer.restart()
        }
    }

    function commitLock() {
        root.lockPending = false
        lockTimeoutTimer.stop()
        lock.locked = true
        root._locked = true
    }

    Timer {
        id: lockTimeoutTimer

        interval: 1500
        onTriggered: {
            if (root.lockPending) {
                root.commitLock()
            }
        }
    }

    LockContext {
        id: lockContext

        onUnlocking: unlockCloseTimer.restart()
        onUnlocked: {
            lock.locked = false
            root._locked = false
        }
    }

    readonly property var primaryScreen: Quickshell.screens[0] ?? null

    // Cache the lock wallpaper at the screen's real pixel size. The scale can arrive after
    // startup on Wayland, so follow it rather than reading it once (a 2x Retina screen was
    // getting a 1280x800 wallpaper stretched to 2560x1600).
    readonly property real primaryScreenDpr: root.primaryScreen ? Math.max(root.primaryScreen.devicePixelRatio ?? 1, 1) : 1

    function updateWallpaperTargetSize() {
        if (root.primaryScreen) {
            lockContext.setWallpaperTargetSize(root.primaryScreen.width * root.primaryScreenDpr,
                                               root.primaryScreen.height * root.primaryScreenDpr)
        }
    }

    onPrimaryScreenChanged: root.updateWallpaperTargetSize()
    onPrimaryScreenDprChanged: root.updateWallpaperTargetSize()
    Component.onCompleted: root.updateWallpaperTargetSize()

    Image {
        id: wallpaperPreloader
        visible: false
        asynchronous: true
        cache: true
        source: lockContext.wallpaperSource
        sourceSize: root.primaryScreen
            ? Qt.size(root.primaryScreen.width * (root.primaryScreen.devicePixelRatio ?? 1),
                       root.primaryScreen.height * (root.primaryScreen.devicePixelRatio ?? 1))
            : undefined
    }

    Image {
        id: avatarPreloader
        visible: false
        asynchronous: true
        cache: true
        source: lockContext.avatarUrl
        sourceSize: root.primaryScreen
            ? Qt.size(56 * (root.primaryScreen.devicePixelRatio ?? 1), 56 * (root.primaryScreen.devicePixelRatio ?? 1))
            : undefined
    }

    Timer {
        id: unlockCloseTimer
        interval: lockContext.unlockAnimDuration
        onTriggered: lockContext.unlocked()
    }

    Binding {
        target: GlassTracker
        property: "sessionLocked"
        value: root.locked
    }

    Binding {
        target: GlassWallpaper
        property: "lockShown"
        value: root.locked
    }

    WlSessionLock {
        id: lock

        // Should the compositor end the lock on its own (if this ever fires for it), follow it.
        onLockedChanged: if (!locked) root._locked = false

        LockSurface {
            lock: lock
            context: lockContext
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): void {
            root.lock()
        }

        function capture(path: string): void {
            root.capturePath = path
            if (lock.locked) {
                captureTimer.restart()
            } else {
                root.lock()
            }
        }

        function isLocked(): bool {
            return root.locked
        }
    }

    GlobalShortcut {
        appid: "lickintosh"
        name: "lock"
        description: "Lock the session"
        onPressed: root.lock()
    }
}
