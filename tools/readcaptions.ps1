# 실행 중인 HIDKeyboard 창의 모든 자식 컨트롤 텍스트를 읽어 코드포인트까지 표시
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class WinRead
{
  delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc cb, IntPtr p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int max);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int max);

  public static List<string> Dump(IntPtr root)
  {
    var outp = new List<string>();
    var sb = new StringBuilder(512);
    GetWindowTextW(root, sb, sb.Capacity);
    outp.Add("[FORM] " + sb.ToString());

    EnumChildWindows(root, delegate(IntPtr h, IntPtr p)
    {
      var t = new StringBuilder(512);
      GetWindowTextW(h, t, t.Capacity);
      var c = new StringBuilder(256);
      GetClassNameW(h, c, c.Capacity);
      string txt = t.ToString();
      if (txt.Length > 60) txt = txt.Substring(0, 60) + "...";
      outp.Add(string.Format("[{0}] {1}", c.ToString(), txt));
      return true;
    }, IntPtr.Zero);
    return outp;
  }
}
'@

$p = Get-Process -Name HIDKeyboard -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Output "HIDKeyboard 프로세스를 찾을 수 없습니다"; exit }

foreach ($line in [WinRead]::Dump($p.MainWindowHandle)) {
  Write-Output $line
  # 텍스트 부분의 코드포인트 표시
  $txt = $line -replace '^\[[^\]]*\]\s*',''
  if ($txt.Length -gt 0 -and $txt.Length -le 40) {
    $cps = ($txt.ToCharArray() | ForEach-Object { 'U+{0:X4}' -f [int]$_ }) -join ' '
    Write-Output "        -> $cps"
  }
}
