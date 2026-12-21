import { app, autoUpdater as nativeUpdater } from "electron";
import electronUpdater from "electron-updater";
import { UpdateController, updatesSupported } from "./update-state.js";
import type { UpdateState } from "./update-state.js";
const { autoUpdater } = electronUpdater;

/**
 * This private macOS package is built without an update feed and disables automatic updates by default. An explicit
 * environment opt-in can enable the existing controller only for a separately audited package that actually carries
 * a feed; this repository's builder configuration never does.
 *
 * Returns nothing in development and nothing by default in this package.
 */
export function installAutoUpdate(deps: {
  /** Called on every state change; the tray redraws its update section from it. */
  readonly changed: (state: UpdateState) => void;
  /** Lets windows close instead of hiding to the tray, immediately before the app quits to install. */
  readonly prepareQuit: () => void;
  /** Whether the app may quit now: false while a call or a recording is live and the person chose to keep it (#21379).
   *  Asked before Restart to update closes anything. */
  readonly mayQuit: () => boolean;
}): UpdateController | undefined {
  if (process.env.PERSONA_DESKTOP_ENABLE_UPDATE !== "1"
    || !updatesSupported(app.isPackaged, process.platform, false)) return undefined;
  autoUpdater.autoDownload = true;
  // Quitting installs a downloaded update; while the app runs, only "Restart to update" does.
  autoUpdater.autoInstallOnAppQuit = true;
  const controller = new UpdateController({
    check: () => autoUpdater.checkForUpdates(),
    install: () => {
      if (!deps.mayQuit()) return; // a call or a recording is live and is kept: no restart
      deps.prepareQuit();
      // Silent, then reopen: the person asked for a restart, not for an installer to click through.
      autoUpdater.quitAndInstall(true, true);
    },
    setTimer: (run, milliseconds) => setTimeout(run, milliseconds),
    clearTimer: handle => clearTimeout(handle as ReturnType<typeof setTimeout>),
    changed: deps.changed,
  });
  autoUpdater.on("update-available", info => controller.dispatch({ type: "available", version: info.version }));
  autoUpdater.on("update-not-available", () => controller.dispatch({ type: "current" }));
  if (process.platform === "darwin") {
    // electron-updater emits update-downloaded when it hands the file to Squirrel.Mac, before the signature and
    // install location are accepted. Only Squirrel's own verdict makes Restart to update actionable; a refusal
    // arrives as an error and returns the controller to the retry schedule.
    nativeUpdater.once("update-downloaded", () => controller.dispatch({ type: "downloaded" }));
  } else {
    autoUpdater.on("update-downloaded", () => controller.dispatch({ type: "downloaded" }));
  }
  autoUpdater.on("error", error => {
    // The web UI stays available; the next scheduled check retries. Only a check the person asked for shows the failure.
    console.warn("Desktop update failed:", error.message);
    controller.dispatch({ type: "failed" });
  });
  if (process.platform !== "darwin") {
    // electron-updater waits for Electron's final `quit` event. AppImage can remain at `will-quit` under its
    // extract-and-run runtime, so its installer never runs. Install synchronously before quitting; BaseUpdater's
    // quitAndInstallCalled guard keeps its own later quit handler from installing a second time.
    // A quit kept on (a call or a recording is live and the person said Cancel, main.ts) installs nothing and leaves this
    // for the quit that goes.
    const installOnQuit = (event: Electron.Event) => {
      if (event.defaultPrevented || controller.state.phase !== "ready") return;
      app.removeListener("before-quit", installOnQuit);
      // BaseUpdater exposes this synchronous operation on the Linux/Windows runtime subclass, but not on the
      // electron-updater package's broad AppUpdater declaration.
      const installer = autoUpdater as typeof autoUpdater & { install?: (silent: boolean, runAfter: boolean) => boolean };
      if (typeof installer.install === "function") installer.install(true, false);
    };
    app.on("before-quit", installOnQuit);
  }
  controller.start();
  return controller;
}
