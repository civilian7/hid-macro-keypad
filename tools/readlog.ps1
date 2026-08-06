# 실행 중인 HIDKeyboard 창의 로그 메모 내용을 그대로 읽어온다.
# GUI 를 직접 볼 수 없을 때 진행 상황과 전송 패킷을 확인하는 용도.

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class LogRead
{
  delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc cb, IntPtr p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int max);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowTextLengthW(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int max);

  public static string Memo(IntPtr root)
  {
    string found = null;
    EnumChildWindows(root, delegate(IntPtr h, IntPtr p)
    {
      var c = new StringBuilder(256);
      GetClassNameW(h, c, c.Capacity);
      if (c.ToString().IndexOf("Memo", StringComparison.OrdinalIgnoreCase) >= 0
       || c.ToString().IndexOf("Edit", StringComparison.OrdinalIgnoreCase) >= 0)
      {
        int len = GetWindowTextLengthW(h);
        if (len > 0)
        {
          var t = new StringBuilder(len + 2);
          GetWindowTextW(h, t, t.Capacity);
          if (found == null || t.Length > found.Length) found = t.ToString();
        }
      }
      return true;
    }, IntPtr.Zero);
    return found ?? "(로그가 비어 있습니다 — 아직 아무 버튼도 누르지 않았거나 앱이 방금 시작됨)";
  }
}
'@

$p = Get-Process -Name HIDKeyboard -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Output "HIDKeyboard 프로세스를 찾을 수 없습니다"; exit }

Write-Output "=== HIDKeyboard 로그 ==="
[LogRead]::Memo($p.MainWindowHandle)
