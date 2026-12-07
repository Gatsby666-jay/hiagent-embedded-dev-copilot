$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Runtime.InteropServices;
public class DI {
  [StructLayout(LayoutKind.Sequential)]
  public struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
  [StructLayout(LayoutKind.Explicit)]
  public struct INPUT { [FieldOffset(0)] public uint type; [FieldOffset(8)] public MOUSEINPUT mi; }
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint n, INPUT[] p, int size);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  static DI() { SetProcessDPIAware(); }
  public static int SW = 2560, SH = 1600;
  public static void MoveAbs(int x, int y) {
    INPUT inp = new INPUT(); inp.type = 0;
    inp.mi.dx = (int)Math.Round(x * 65535.0 / (SW - 1));
    inp.mi.dy = (int)Math.Round(y * 65535.0 / (SH - 1));
    inp.mi.dwFlags = 0x0001 | 0x8000;
    SendInput(1, new INPUT[]{inp}, Marshal.SizeOf(typeof(INPUT)));
  }
  public static void Down() { INPUT i = new INPUT(); i.type = 0; i.mi.dwFlags = 0x0002; SendInput(1, new INPUT[]{i}, Marshal.SizeOf(typeof(INPUT))); }
  public static void Up()   { INPUT i = new INPUT(); i.type = 0; i.mi.dwFlags = 0x0004; SendInput(1, new INPUT[]{i}, Marshal.SizeOf(typeof(INPUT))); }
  public static void Click(int x, int y) { MoveAbs(x,y); System.Threading.Thread.Sleep(150); Down(); System.Threading.Thread.Sleep(120); Up(); System.Threading.Thread.Sleep(150); }
  public static void Drag(int x1,int y1,int x2,int y2) { Drag(x1,y1,x2,y2,40,30); }
  public static void Drag(int x1,int y1,int x2,int y2,int steps,int ms) {
    MoveAbs(x1,y1); System.Threading.Thread.Sleep(300);
    Down(); System.Threading.Thread.Sleep(300);
    for (int k=1;k<=steps;k++){ MoveAbs(x1+(x2-x1)*k/steps, y1+(y2-y1)*k/steps); System.Threading.Thread.Sleep(ms); }
    System.Threading.Thread.Sleep(400); Up(); System.Threading.Thread.Sleep(400);
  }
}
"@ -ErrorAction SilentlyContinue

Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Runtime.InteropServices;
public class SHOT {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public static void Shot(string path, int x, int y, int w, int h) {
    SetProcessDPIAware();
    using (System.Drawing.Bitmap bmp = new System.Drawing.Bitmap(w, h)) {
      using (System.Drawing.Graphics g = System.Drawing.Graphics.FromImage(bmp)) {
        g.CopyFromScreen(x, y, 0, 0, new System.Drawing.Size(w, h));
      }
      bmp.Save(path, System.Drawing.Imaging.ImageFormat.Png);
    }
  }
}
"@ -ErrorAction SilentlyContinue

function Click2([int]$x, [int]$y) { [DI]::Click($x, $y) }
function Drag2([int]$x1,[int]$y1,[int]$x2,[int]$y2) { [DI]::Drag($x1,$y1,$x2,$y2) }
function DragSlow([int]$x1,[int]$y1,[int]$x2,[int]$y2) { [DI]::Drag($x1,$y1,$x2,$y2,60,40) }
function Shot2([string]$path) { [SHOT]::Shot($path, 0, 0, 2560, 1600); Write-Output $path }
function ShotRegion([string]$path,[int]$x,[int]$y,[int]$w,[int]$h) { [SHOT]::Shot($path, $x, $y, $w, $h); Write-Output $path }
