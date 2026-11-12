#!/usr/bin/env bash
# Show a Windows toast for a Claude Code Notification hook event read from stdin.
set -euo pipefail
msg="$(jq -r '.message // "Claude Code needs your attention"')"
msg="${msg//\'/\'\'}"
powershell.exe -NoProfile -Command "
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
\$x = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
\$t = \$x.GetElementsByTagName('text')
\$t.Item(0).AppendChild(\$x.CreateTextNode('Claude Code')) | Out-Null
\$t.Item(1).AppendChild(\$x.CreateTextNode('$msg')) | Out-Null
\$id = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier(\$id).Show([Windows.UI.Notifications.ToastNotification]::new(\$x))
" >/dev/null 2>&1 || true
