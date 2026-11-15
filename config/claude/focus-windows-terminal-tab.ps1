# Handle a `claude-focus:<distro>/<pts>/<pid>` URI from a `notify-windows.ps1` toast:
# select the Windows Terminal tab running Claude Code process `<pid>` on `/dev/pts/<pts>`,
# and bring its window to the front.
#
# Windows Terminal doesn't expose which tab owns which terminal,
# so briefly retitle that terminal with a unique marker (through `-TitleHelper`),
# find the tab showing the marker with UI Automation, and then restore its title.
param(
    [Parameter(Mandatory)][string]$Uri,
    [Parameter(Mandatory)][string]$TitleHelper
)
$ErrorActionPreference = 'Stop'

if ($Uri -notmatch '^claude-focus:([^/]+)/(\d+)/(\d+)/?$') { exit 1 }
$distro = $Matches[1]
$pts = $Matches[2]
$claudePid = $Matches[3]

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Win32 {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
}
'@
$ae = [System.Windows.Automation.AutomationElement]
$scope = [System.Windows.Automation.TreeScope]

function Get-Tabs {
    $windowCond = New-Object System.Windows.Automation.PropertyCondition($ae::ClassNameProperty, 'CASCADIA_HOSTING_WINDOW_CLASS')
    $tabCond = New-Object System.Windows.Automation.PropertyCondition($ae::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
    foreach ($window in $ae::RootElement.FindAll($scope::Children, $windowCond)) {
        foreach ($tab in $window.FindAll($scope::Descendants, $tabCond)) {
            [pscustomobject]@{ Window = $window; Tab = $tab; Name = $tab.Current.Name }
        }
    }
}

function Set-TabTitle([string]$title) {
    & wsl.exe -d $distro -e $TitleHelper --set-tab-title $claudePid $pts $title
    return $LASTEXITCODE -eq 0
}

$before = @{}
foreach ($t in Get-Tabs) { $before[$t.Tab.GetRuntimeId() -join '.'] = $t.Name }

$marker = "claude-focus-$([guid]::NewGuid())"
if (-not (Set-TabTitle $marker)) { exit 1 }

$found = $null
$deadline = (Get-Date).AddSeconds(3)
while (-not $found -and (Get-Date) -lt $deadline) {
    $found = Get-Tabs | Where-Object Name -eq $marker | Select-Object -First 1
    if (-not $found) { Start-Sleep -Milliseconds 50 }
}

if ($found) {
    $hwnd = [IntPtr]$found.Window.Current.NativeWindowHandle
    if ([Win32]::IsIconic($hwnd)) { [Win32]::ShowWindow($hwnd, 9) | Out-Null } # `SW_RESTORE`
    # A tap of Alt lets a background process take the foreground.
    [Win32]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero)
    [Win32]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [Win32]::SetForegroundWindow($hwnd) | Out-Null
    $found.Tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
}

# Put the old title back; if the tab never showed the marker, the best guess is the profile name.
$old = 'Ubuntu'
if ($found) {
    $saved = $before[$found.Tab.GetRuntimeId() -join '.']
    if ($saved) { $old = $saved }
}
Set-TabTitle $old | Out-Null
