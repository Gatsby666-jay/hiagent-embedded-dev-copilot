$ErrorActionPreference = 'Stop'
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
. (Join-Path $PSScriptRoot 'gui.ps1')

function Get-ChromeRoot {
  $root = [System.Windows.Automation.AutomationElement]::RootElement
  # 动态查找带主窗口的 Chrome 进程（PID 会随浏览器重启变化）
  $procs = Get-Process chrome -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
  foreach ($p in $procs) {
    $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)
    $el = $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $cond)
    if ($el) { return $el }
  }
  throw "no Chrome main window found"
}

function Get-Elements {
  param([string]$TypeFilter = 'Edit|Button|Document|ComboBox|Text|MenuItem|Hyperlink|TabItem|CheckBox|RadioButton|ListItem|Image|Pane|Group|List')
  $w = Get-ChromeRoot
  $all = $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $n = 0
  foreach ($e in $all) {
    $n++
    $c = $e.Current
    $ct = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
    if ($ct -notmatch $TypeFilter) { continue }
    $r = $c.BoundingRectangle
    $x = '?'; $y = '?'; $ww = '?'; $hh = '?'; $cx = '?'; $cy = '?'
    try {
      $dx = [double]$r.X; $dy = [double]$r.Y; $dw = [double]$r.Width; $dh = [double]$r.Height
      if (-not ([double]::IsInfinity($dx) -or [double]::IsNaN($dx))) {
        $x = [int]$dx; $y = [int]$dy; $ww = [int]$dw; $hh = [int]$dh
        $cx = [int]($dx + $dw / 2); $cy = [int]($dy + $dh / 2)
      }
    } catch {}
    $val = ''
    $vp = $null
    if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) { $val = $vp.Current.Value }
    $nm = $c.Name
    if ($nm.Length -gt 70) { $nm = $nm.Substring(0, 70) }
    Write-Output ("#{0}|{1}|{2}|{3},{4}|c={5},{6}|val={7}" -f $n, $ct, $nm, $x, $y, $cx, $cy, $val)
  }
}

function Get-ControlType {
  param([string]$Name)
  return [System.Windows.Automation.ControlType].GetField($Name).GetValue($null)
}

function Click-Name {
  param([string]$Name, [string]$Type = 'Button', [int]$Index = 0)
  $w = Get-ChromeRoot
  $ct = Get-ControlType -Name $Type
  $c1 = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $Name)
  $c2 = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $ct)
  $cond = New-Object System.Windows.Automation.AndCondition($c1, $c2)
  $hits = $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
  if ($hits.Count -eq 0) { throw "no $Type named '$Name'" }
  $el = $hits[[Math]::Min($Index, $hits.Count - 1)]
  $r = $el.Current.BoundingRectangle
  $cx = [int]([double]$r.X + [double]$r.Width / 2)
  $cy = [int]([double]$r.Y + [double]$r.Height / 2)
  Invoke-Click -X $cx -Y $cy
  Write-Output "clicked '$Name' at $cx,$cy (hits=$($hits.Count))"
}

function Click-Contains {
  param([string]$NamePart, [string]$Type = 'Button')
  $w = Get-ChromeRoot
  $ct = Get-ControlType -Name $Type
  $c2 = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $ct)
  $hits = $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, $c2)
  foreach ($el in $hits) {
    if ($el.Current.Name -like "*$NamePart*") {
      $r = $el.Current.BoundingRectangle
      $cx = [int]([double]$r.X + [double]$r.Width / 2)
      $cy = [int]([double]$r.Y + [double]$r.Height / 2)
      Invoke-Click -X $cx -Y $cy
      Write-Output "clicked '$($el.Current.Name)' at $cx,$cy"
      return
    }
  }
  throw "no $Type containing '$NamePart'"
}
