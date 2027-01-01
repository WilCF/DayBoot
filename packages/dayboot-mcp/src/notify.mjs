/**
 * Safe cross-platform desktop notification helper.
 * Untrusted text is NEVER interpolated into shell or script source:
 * - macOS: passed via `osascript` argv
 * - Linux / Raspberry Pi: passed via `notify-send` argv (skips cleanly on headless Pi)
 * - Windows: passed via environment variables to PowerShell WinRT toast
 */
import { execFileSync } from "node:child_process";

export function detectNotifier(platform = process.platform) {
  if (platform === "darwin") return { kind: "osascript", available: true };
  if (platform === "win32") return { kind: "powershell", available: true };
  if (platform === "linux") {
    try {
      execFileSync("which", ["notify-send"], { stdio: "ignore" });
      const hasDisplay = Boolean(process.env.DISPLAY || process.env.WAYLAND_DISPLAY);
      return { kind: "notify-send", available: hasDisplay };
    } catch {
      return { kind: "none", available: false };
    }
  }
  return { kind: "none", available: false };
}

export function sendNotification(title, body, { platform = process.platform } = {}) {
  const safeTitle = String(title || "DayBoot").slice(0, 120);
  const safeBody = String(body || "").slice(0, 800);
  if (!safeBody.trim()) return { sent: false, reason: "empty_body" };

  try {
    if (platform === "darwin") {
      execFileSync("/usr/bin/osascript", [
        "-e", "on run argv",
        "-e", "display notification (item 2 of argv) with title (item 1 of argv)",
        "-e", "end run",
        "--", safeTitle, safeBody
      ], { stdio: "ignore" });
      return { sent: true, via: "osascript" };
    }

    if (platform === "linux") {
      if (!process.env.DISPLAY && !process.env.WAYLAND_DISPLAY) {
        return { sent: false, reason: "headless" };
      }
      execFileSync("notify-send", ["--", safeTitle, safeBody], { stdio: "ignore" });
      return { sent: true, via: "notify-send" };
    }

    if (platform === "win32") {
      const psScript = [
        "$ErrorActionPreference = 'Stop'",
        "$null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]",
        "$null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]",
        "$xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)",
        "$texts = $xml.GetElementsByTagName('text')",
        "$texts.Item(0).AppendChild($xml.CreateTextNode($env:DAYBOOT_NOTIFY_TITLE)) | Out-Null",
        "$texts.Item(1).AppendChild($xml.CreateTextNode($env:DAYBOOT_NOTIFY_BODY)) | Out-Null",
        "$toast = [Windows.UI.Notifications.ToastNotification]::new($xml)",
        "[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('DayBoot').Show($toast)"
      ].join("; ");
      execFileSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", psScript], {
        stdio: "ignore",
        env: { ...process.env, DAYBOOT_NOTIFY_TITLE: safeTitle, DAYBOOT_NOTIFY_BODY: safeBody }
      });
      return { sent: true, via: "powershell" };
    }

    return { sent: false, reason: "unsupported_platform" };
  } catch (err) {
    return { sent: false, reason: err instanceof Error ? err.message : String(err) };
  }
}
