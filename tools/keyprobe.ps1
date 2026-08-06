# 키 실측 도구 — 눌린 키의 가상 키 코드를 표시한다.
# 키패드 물리 키 번호를 확인할 때 사용한다 (F13~F18 은 화면에 글자를 남기지 않으므로
# 일반 편집기로는 어느 키가 눌렸는지 알 수 없다).
#
# 목록은 Label 로 그린다. ListBox 를 쓰면 화살표 키가 선택 이동으로 먹혀서
# 노브(← / →)를 돌릴 때 값이 제대로 안 잡힌다.
#
# 사용법: 이 창에 포커스를 둔 채로 키패드의 물리 키를 하나씩 누른다.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:KeyLog = New-Object System.Collections.Generic.List[string]

$form = New-Object System.Windows.Forms.Form
$form.Text = '키 실측 — 키패드의 키를 눌러보세요'
$form.Size = New-Object System.Drawing.Size(560, 500)
$form.StartPosition = 'CenterScreen'
$form.KeyPreview = $true
$form.TopMost = $true
$form.BackColor = [System.Drawing.Color]::FromArgb(28, 28, 32)

$current = New-Object System.Windows.Forms.Label
$current.Dock = 'Top'
$current.Height = 110
$current.TextAlign = 'MiddleCenter'
$current.Font = New-Object System.Drawing.Font('Segoe UI', 30, [System.Drawing.FontStyle]::Bold)
$current.ForeColor = [System.Drawing.Color]::FromArgb(120, 220, 160)
$current.Text = '키를 누르세요'
$form.Controls.Add($current)

$hint = New-Object System.Windows.Forms.Label
$hint.Dock = 'Bottom'
$hint.Height = 52
$hint.TextAlign = 'MiddleCenter'
$hint.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$hint.ForeColor = [System.Drawing.Color]::FromArgb(150, 150, 160)
$hint.Text = "F13=124  F14=125  F15=126  F16=127  F17=128  F18=129`r`nEsc 닫기   Backspace 목록 지우기"
$form.Controls.Add($hint)

$logLabel = New-Object System.Windows.Forms.Label
$logLabel.Dock = 'Fill'
$logLabel.Font = New-Object System.Drawing.Font('Consolas', 11)
$logLabel.ForeColor = [System.Drawing.Color]::FromArgb(220, 220, 225)
$logLabel.Padding = New-Object System.Windows.Forms.Padding(14, 6, 6, 6)
$logLabel.Text = ''
$form.Controls.Add($logLabel)

$form.Add_KeyDown({
  param($sender, $e)

  $e.SuppressKeyPress = $true
  $e.Handled = $true

  if ($e.KeyCode -eq 'Escape') { $form.Close(); return }

  if ($e.KeyCode -eq 'Back') {
    $script:KeyLog.Clear()
    $logLabel.Text = ''
    $current.Text = '목록을 지웠습니다'
    return
  }

  $mods = @()
  if ($e.Control) { $mods += 'Ctrl' }
  if ($e.Shift)   { $mods += 'Shift' }
  if ($e.Alt)     { $mods += 'Alt' }
  $modText = if ($mods.Count) { ($mods -join '+') + '+' } else { '' }

  $name = "$modText$($e.KeyCode)"
  $current.Text = $name

  $script:KeyLog.Insert(0, ("{0,2}.  {1,-24} VK={2,-4} 0x{2:X2}" -f ($script:KeyLog.Count + 1), $name, $e.KeyValue))
  if ($script:KeyLog.Count -gt 14) { $script:KeyLog.RemoveAt(14) }

  $logLabel.Text = ($script:KeyLog -join "`r`n")
})

[void]$form.ShowDialog()
