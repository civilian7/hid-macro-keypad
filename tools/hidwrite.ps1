# 키패드에 실측용 매핑을 직접 굽는다 (앱 GUI 없이 프로토콜만 검증).
#
#   레이어 1 전환 -> 키 1~6 에 F13~F18 매핑 -> 플래시 저장
#
# 사용법:  pwsh -ExecutionPolicy Bypass -File hidwrite.ps1
#          pwsh ... -File hidwrite.ps1 -Restore     # 키 1~6 을 비운다

param(
  [switch]$Restore,     # 키 1~6 을 비운다
  [switch]$Phase2,      # 노브 번호(13/14/15)와 modifier 비트를 검증한다
  [switch]$LayerTest,   # 레이어 1/2/3 의 키 1 에 F13/F14/F15 를 굽는다
  [int]$SwitchTo = 0,   # 지정 레이어로 전환만 한다 (1~3)
  [switch]$MediaTest,   # 노브에 볼륨-/음소거/볼륨+ 를, 키 1 에 휠 위로를 굽는다
  [int]$LedMode = -1    # LED 모드를 설정한다 (0 / 1 / 2)
)

Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;

public class HidWrite
{
  const int DIGCF_PRESENT = 0x2;
  const int DIGCF_DEVICEINTERFACE = 0x10;

  [StructLayout(LayoutKind.Sequential)]
  struct SP_DEVICE_INTERFACE_DATA { public int cbSize; public Guid g; public int Flags; public IntPtr Reserved; }
  [StructLayout(LayoutKind.Sequential)]
  struct HIDD_ATTRIBUTES { public int Size; public ushort VendorID; public ushort ProductID; public ushort VersionNumber; }

  [DllImport("setupapi.dll", CharSet = CharSet.Unicode)]
  static extern IntPtr SetupDiGetClassDevs(ref Guid g, string e, IntPtr h, int f);
  [DllImport("setupapi.dll")]
  static extern bool SetupDiEnumDeviceInterfaces(IntPtr s, IntPtr d, ref Guid g, int i, ref SP_DEVICE_INTERFACE_DATA a);
  [DllImport("setupapi.dll", CharSet = CharSet.Unicode)]
  static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr s, ref SP_DEVICE_INTERFACE_DATA a, IntPtr d, int sz, ref int req, IntPtr di);
  [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
  [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid g);
  [DllImport("hid.dll")] static extern bool HidD_GetAttributes(IntPtr h, ref HIDD_ATTRIBUTES a);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern IntPtr CreateFile(string n, uint a, uint s, IntPtr sec, uint d, uint f, IntPtr t);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("kernel32.dll", SetLastError = true)]
  static extern bool WriteFile(IntPtr h, byte[] b, int len, out int written, IntPtr ov);

  public static IntPtr Open()
  {
    Guid hid; HidD_GetHidGuid(out hid);
    IntPtr set = SetupDiGetClassDevs(ref hid, null, IntPtr.Zero, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    var did = new SP_DEVICE_INTERFACE_DATA(); did.cbSize = Marshal.SizeOf(did);
    int i = 0;
    try
    {
      while (SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref hid, i, ref did))
      {
        i++;
        int need = 0;
        SetupDiGetDeviceInterfaceDetail(set, ref did, IntPtr.Zero, 0, ref need, IntPtr.Zero);
        if (need == 0) continue;
        IntPtr buf = Marshal.AllocHGlobal(need);
        try
        {
          Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
          if (!SetupDiGetDeviceInterfaceDetail(set, ref did, buf, need, ref need, IntPtr.Zero)) continue;
          string path = Marshal.PtrToStringUni(IntPtr.Add(buf, 4));
          if (path == null || path.ToLower().IndexOf("mi_01") < 0) continue;
          IntPtr h = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
          if (h == (IntPtr)(-1)) continue;
          var at = new HIDD_ATTRIBUTES(); at.Size = Marshal.SizeOf(at);
          if (HidD_GetAttributes(h, ref at) && at.VendorID == 0x1189 && at.ProductID == 0x8890)
          {
            Console.WriteLine("장치 열기 성공: " + path);
            return h;
          }
          CloseHandle(h);
        }
        finally { Marshal.FreeHGlobal(buf); }
      }
    }
    finally { SetupDiDestroyDeviceInfoList(set); }
    return (IntPtr)(-1);
  }

  // ReportID 3 + 8바이트 페이로드를 65바이트 리포트로 전송
  public static bool Send(IntPtr h, byte[] payload, string label)
  {
    byte[] b = new byte[65];
    b[0] = 3;
    for (int i = 0; i < payload.Length && i < 8; i++) b[i + 1] = payload[i];
    int wr;
    bool ok = WriteFile(h, b, 65, out wr, IntPtr.Zero);
    int err = Marshal.GetLastWin32Error();
    var sb = new StringBuilder();
    for (int i = 0; i < 8; i++) sb.Append(b[i + 1].ToString("X2") + " ");
    Console.WriteLine(string.Format("  {0,-28} {1}  -> {2}{3}",
      label, sb.ToString().Trim(), ok ? "OK" : "실패", ok ? "" : " (err " + err + ")"));
    return ok;
  }

  public static void Close(IntPtr h) { CloseHandle(h); }
}
'@

$h = [HidWrite]::Open()
if ($h -eq [IntPtr]::new(-1)) { Write-Output "장치를 찾지 못했습니다 (mi_01 / VID 1189 / PID 8890)"; exit 1 }

try {
  if ($SwitchTo -ge 1 -and $SwitchTo -le 3) {
    Write-Output "`n--- 레이어 $SwitchTo 로 전환만 ---"
    [void][HidWrite]::Send($h, [byte[]](0xA1, $SwitchTo), "레이어 $SwitchTo")
    Write-Output "`n완료. 키패드의 키 1(좌상단)을 눌러 확인하세요."
    exit 0
  }

  if ($LayerTest) {
    # 레이어별로 키 1 에 다른 값을 굽는다. 레이어가 장치에 실제로 저장되는지,
    # 그리고 키패드 자체 조작으로 전환되는지 확인하기 위한 실험이다.
    $codes = @{ 1 = 0x68; 2 = 0x69; 3 = 0x6A }   # F13 / F14 / F15
    foreach ($layer in 1, 2, 3) {
      Write-Output "`n--- 레이어 $layer : 키 1 -> F$(12 + $layer) ---"
      [void][HidWrite]::Send($h, [byte[]](0xA1, $layer), "레이어 $layer 전환")
      $typeByte = ($layer -shl 4) -bor 1
      [void][HidWrite]::Send($h, [byte[]](0x01, $typeByte, 0x01, 0x00, 0x00, 0x00),          '키 1 순번0 (헤더)')
      [void][HidWrite]::Send($h, [byte[]](0x01, $typeByte, 0x01, 0x01, 0x00, $codes[$layer]), "키 1 순번1 -> F$(12 + $layer)")
    }

    Write-Output "`n--- 플래시 저장 ---"
    [void][HidWrite]::Send($h, [byte[]](0xAA, 0xAA), '플래시 저장')
    Write-Output "`n완료. 이제 키패드만으로 레이어가 바뀌는지 확인하세요."
    exit 0
  }

  Write-Output "`n--- 레이어 1 전환 ---"
  [void][HidWrite]::Send($h, [byte[]](0xA1, 0x01), '레이어 전환')

  if ($LedMode -ge 0) {
    # LED 는 키 번호 자리에 0xB0 을 넣는 전역 커맨드다. 타입 니블은 8,
    # 모드 번호가 [2] 자리에 들어간다. 근거는 설계 스펙 2.6 / 2.4.1 절.
    Write-Output "`n--- LED 모드 $LedMode ---"
    [void][HidWrite]::Send($h, [byte[]](0xB0, 0x18, $LedMode), "LED 모드 $LedMode")

    Write-Output "`n--- 플래시 저장 ---"
    [void][HidWrite]::Send($h, [byte[]](0xAA, 0xAA), '플래시 저장')
    Write-Output "`n완료. 키패드의 LED 상태를 확인하세요."
    exit 0
  }

  if ($MediaTest) {
    # 멀티미디어(타입 2)와 마우스(타입 3)는 순번 개념이 없고 패킷 하나로 끝난다.
    # 코드가 [2] 자리에 들어간다. 근거는 설계 스펙 2.4.1 절.
    Write-Output "`n--- 노브에 볼륨 조절 (멀티미디어, 타입 2) ---"
    #  13 좌회전 -> 볼륨 감소 $EA,  14 누르기 -> 음소거 $E2,  15 우회전 -> 볼륨 증가 $E9
    $media = @{ 13 = @(0xEA, '볼륨 감소'); 14 = @(0xE2, '음소거'); 15 = @(0xE9, '볼륨 증가') }
    foreach ($k in 13, 14, 15) {
      [void][HidWrite]::Send($h, [byte[]]($k, 0x12, $media[$k][0]), ("키 $k -> " + $media[$k][1]))
    }

    Write-Output "`n--- 키 1 에 휠 위로, 키 2 에 휠 아래로 (마우스, 타입 3) ---"
    #  [2] 버튼  [3] X  [4] Y  [5] 휠
    [void][HidWrite]::Send($h, [byte[]](0x01, 0x13, 0x00, 0x00, 0x00, 0x01), '키 1 -> 휠 위로')
    [void][HidWrite]::Send($h, [byte[]](0x02, 0x13, 0x00, 0x00, 0x00, 0xFF), '키 2 -> 휠 아래로')

    Write-Output "`n--- 키 3 에 마우스 가운데 버튼 ---"
    [void][HidWrite]::Send($h, [byte[]](0x03, 0x13, 0x04, 0x00, 0x00, 0x00), '키 3 -> 가운데 버튼')

    Write-Output "`n--- 플래시 저장 ---"
    [void][HidWrite]::Send($h, [byte[]](0xAA, 0xAA), '플래시 저장')
    Write-Output "`n완료. 노브를 돌려 볼륨이 조절되는지, 키 1/2 로 스크롤이 되는지 확인하세요."
    exit 0
  }

  if ($Phase2) {
    # 1) modifier 비트 검증 — 키 1 에 Ctrl+Shift+S ($01|$02 = $03, S = $16)
    Write-Output "`n--- 키 1 에 Ctrl+Shift+S (modifier 비트 검증) ---"
    [void][HidWrite]::Send($h, [byte[]](0x01, 0x11, 0x01, 0x00, 0x03, 0x00), '키 1 순번0 (헤더)')
    [void][HidWrite]::Send($h, [byte[]](0x01, 0x11, 0x01, 0x01, 0x03, 0x16), '키 1 순번1 -> Ctrl+Shift+S')

    # 2) 노브 키 번호 검증 — 13/14/15 에 F19/F20/F21
    Write-Output "`n--- 노브 13/14/15 에 F19/F20/F21 (노브 번호 검증) ---"
    $knob = @{ 13 = 0x6E; 14 = 0x6F; 15 = 0x70 }
    foreach ($k in 13, 14, 15) {
      [void][HidWrite]::Send($h, [byte[]]($k, 0x11, 0x01, 0x00, 0x00, 0x00),      "키 $k 순번0 (헤더)")
      [void][HidWrite]::Send($h, [byte[]]($k, 0x11, 0x01, 0x01, 0x00, $knob[$k]), "키 $k 순번1 -> F$(6 + $k)")
    }
  }
  elseif ($Restore) {
    Write-Output "`n--- 키 1~6 비우기 ---"
    foreach ($k in 1..6) {
      [void][HidWrite]::Send($h, [byte[]]($k, 0x11, 0x00, 0x00, 0x00, 0x00), "키 $k 비움")
    }
  }
  else {
    Write-Output "`n--- 키 1~6 에 F13~F18 매핑 ---"
    # 원본 앱 IL 의 Download_Click 루프는 V_0 = 0 .. buff[2] (이하) 로 돌고,
    # case 0 은 키코드 자리에 항상 0 을 넣는다. 즉 순번 0 은 헤더이고 실제 키는
    # 순번 1 부터다. 조합 1개짜리 키도 패킷 2개(순번 0, 1)를 보내야 한다.
    #
    #   [키번호][(레이어1<<4)|키보드1=0x11][조합수][순번][modifier][키코드]
    #
    # F13=0x68 F14=0x69 F15=0x6A F16=0x6B F17=0x6C F18=0x6D
    $codes = 0x68, 0x69, 0x6A, 0x6B, 0x6C, 0x6D
    foreach ($i in 0..5) {
      $k = $i + 1
      [void][HidWrite]::Send($h, [byte[]]($k, 0x11, 0x01, 0x00, 0x00, 0x00),      "키 $k 순번0 (헤더)")
      [void][HidWrite]::Send($h, [byte[]]($k, 0x11, 0x01, 0x01, 0x00, $codes[$i]), "키 $k 순번1 -> F$(12 + $k)")
    }
  }

  Write-Output "`n--- 플래시 저장 ---"
  [void][HidWrite]::Send($h, [byte[]](0xAA, 0xAA), '플래시 저장')
  Write-Output "`n완료. 키패드의 물리 키를 눌러 확인하세요."
}
finally {
  [HidWrite]::Close($h)
}
