Add-Type -ReferencedAssemblies System.Drawing @"
using System;
using System.Runtime.InteropServices;
public class SC {
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  static SC() { SetProcessDPIAware(); }
  public static void Scroll(int x, int y, int clicks) {
    SetProcessDPIAware();
    SetCursorPos(x, y);
    System.Threading.Thread.Sleep(250);
    int n = Math.Abs(clicks);
    uint flag = (uint)(clicks > 0 ? 120 : -120);
    for (int i = 0; i < n; i++) {
      mouse_event(0x0800, 0, 0, flag, UIntPtr.Zero);
      System.Threading.Thread.Sleep(130);
    }
  }
}
"@
