$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

if (-not ('Win32Gui' -as [type])) {
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32Gui {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint c);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
}

function Enable-Dpi { [void][Win32Gui]::SetProcessDPIAware() }

function Get-Scale {
  Enable-Dpi
  $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
  $s = $g.DpiX / 96.0
  $g.Dispose()
  return $s
}

function Get-ScreenSize {
  Enable-Dpi
  $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
  return "$($b.Width)x$($b.Height)"
}

function Save-Shot {
  param([string]$Path, [switch]$Virtual)
  Enable-Dpi
  if ($Virtual) { $b = [System.Windows.Forms.SystemInformation]::VirtualScreen }
  else { $b = [System.Windows.Forms.SystemInformation]::VirtualScreen }
  $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($b.X, $b.Y, 0, 0, $bmp.Size)
  $dir = Split-Path -Parent $Path
  if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  return $Path
}

function Save-ShotRegion {
  param([string]$Path, [int]$X, [int]$Y, [int]$W, [int]$H)
  Enable-Dpi
  $bmp = New-Object System.Drawing.Bitmap($W, $H)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($X, $Y, 0, 0, (New-Object System.Drawing.Size($W, $H)))
  $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $bmp.Dispose()
  return $Path
}

function Get-TopWindows {
  Enable-Dpi
  $root = [System.Windows.Automation.AutomationElement]::RootElement
  $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)
  $out = @()
  foreach ($w in $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)) {
    $c = $w.Current
    $r = $c.BoundingRectangle
    $bad = $false
    foreach ($v in @($r.X, $r.Y, $r.Width, $r.Height)) { if ([double]::IsInfinity([double]$v) -or [double]::IsNaN([double]$v)) { $bad = $true } }
    $xi = 0; $yi = 0; $wi = 0; $hi = 0
    if (-not $bad) {
      if ([double]$r.X -gt 100000 -or [double]$r.X -lt -100000) { $bad = $true }
      elseif ([double]$r.Width -gt 100000) { $bad = $true }
      else { $xi = [int]$r.X; $yi = [int]$r.Y; $wi = [int]$r.Width; $hi = [int]$r.Height }
    }
    $out += [pscustomobject]@{
      Name = $c.Name
      Pid = $c.ProcessId
      Class = $c.ClassName
      Handle = $c.NativeWindowHandle
      X = $xi; Y = $yi; W = $wi; H = $hi
      Offscreen = $bad
    }
  }
  return $out
}

function Focus-Window {
  param([int]$TargetPid, [string]$TitleLike)
  $ws = Get-TopWindows
  $t = $ws | Where-Object { $_.Pid -eq $TargetPid -and ($TitleLike -eq '' -or $_.Name -like "*$TitleLike*") } | Select-Object -First 1
  if (-not $t) { throw "window not found (pid=$TargetPid title=$TitleLike)" }
  $h = [IntPtr]$t.Handle
  [void][Win32Gui]::ShowWindow($h, 9)
  [void][Win32Gui]::SetForegroundWindow($h)
  Start-Sleep -Milliseconds 400
  return $t
}

function Invoke-Click {
  param([int]$X, [int]$Y, [string]$Button = 'left', [int]$Times = 1)
  Enable-Dpi
  [void][Win32Gui]::SetCursorPos($X, $Y)
  Start-Sleep -Milliseconds 120
  for ($i = 0; $i -lt $Times; $i++) {
    if ($Button -eq 'right') {
      [Win32Gui]::mouse_event(0x0008, 0, 0, 0, [UIntPtr]::Zero)
      [Win32Gui]::mouse_event(0x0010, 0, 0, 0, [UIntPtr]::Zero)
    } else {
      [Win32Gui]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
      [Win32Gui]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
    }
    Start-Sleep -Milliseconds 80
  }
  Start-Sleep -Milliseconds 200
}

function Set-Text {
  param([Parameter(Mandatory=$true)][string]$Text)
  Set-Clipboard -Value $Text
  Start-Sleep -Milliseconds 120
  [System.Windows.Forms.SendKeys]::SendWait('^v')
  Start-Sleep -Milliseconds 250
}

function Send-Keys {
  param([Parameter(Mandatory=$true)][string]$Keys)
  [System.Windows.Forms.SendKeys]::SendWait($Keys)
  Start-Sleep -Milliseconds 200
}

function Send-KeyName {
  param([string]$Name, [switch]$Ctrl, [switch]$Shift, [switch]$Alt)
  $mods = ''
  if ($Ctrl) { $mods += '^' }
  if ($Shift) { $mods += '+' }
  if ($Alt) { $mods += '%' }
  [System.Windows.Forms.SendKeys]::SendWait($mods + $Name)
  Start-Sleep -Milliseconds 200
}

