# Show a Windows toast for `notify-windows.sh`.
# With `-Launch`, clicking the toast opens that `claude-focus:` URI,
# whose handler this registers (per user, in `HKCU`) to run `-FocusScript`.
param(
    [Parameter(Mandatory)][string]$Title,
    [Parameter(Mandatory)][string]$Body,
    [string]$Launch = '',
    [string]$FocusScript = '',
    [string]$TitleHelper = ''
)
$ErrorActionPreference = 'Stop'

if ($Launch -and $FocusScript) {
    # Re-register every time, so the handler follows wherever the scripts live.
    # `conhost --headless` runs PowerShell with no window,
    # where a plain `powershell.exe` would open in a new Windows Terminal window.
    $key = 'HKCU:\Software\Classes\claude-focus'
    $command = "conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$FocusScript`" -TitleHelper `"$TitleHelper`" -Uri `"%1`""
    New-Item -Path "$key\shell\open\command" -Force | Out-Null
    Set-ItemProperty -Path $key -Name '(Default)' -Value 'URL:Claude Code tab'
    Set-ItemProperty -Path $key -Name 'URL Protocol' -Value ''
    Set-ItemProperty -Path "$key\shell\open\command" -Name '(Default)' -Value $command
}

# Build the XML with the DOM, not by pasting strings into it,
# so quotes or `<` in a message can't break it.
$xml = New-Object System.Xml.XmlDocument
$toast = $xml.AppendChild($xml.CreateElement('toast'))
if ($Launch) {
    $toast.SetAttribute('activationType', 'protocol')
    $toast.SetAttribute('launch', $Launch)
}
$binding = $toast.AppendChild($xml.CreateElement('visual')).AppendChild($xml.CreateElement('binding'))
$binding.SetAttribute('template', 'ToastGeneric')
foreach ($line in @($Title) + ($Body -split "`n")) {
    $binding.AppendChild($xml.CreateElement('text')).InnerText = $line
}

[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml.OuterXml)
$id = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show([Windows.UI.Notifications.ToastNotification]::new($doc))
