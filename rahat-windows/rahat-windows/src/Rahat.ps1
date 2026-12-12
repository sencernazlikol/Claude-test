<#
    Rahat - Windows için rahatlık paneli
    Lisans: MIT
    Kaynak: https://github.com/KULLANICI_ADIN/rahat-windows

    Hiçbir şey kurmaz, hiçbir veri toplamaz. Yaptığı her işlem alttaki kutuya yazılır.
#>

$script:AppName = 'Rahat'
$script:Version = '1.0.0'
$script:BreakActive = $false
$script:ReallyExit = $false
$script:NextBreak = [datetime]::Now
$script:BreakTips = @(
    'Gözlerini ekrandan çevir ve 20 saniye boyunca uzaktaki bir şeye bak.',
    'Omuzlarını bırak, derin bir nefes al ve yavaşça ver.',
    'Ayağa kalk, kollarını yukarı uzat ve biraz esne.',
    'Bir bardak su içmeye ne dersin?',
    'Gözlerini birkaç kez yavaşça kırp, sonra kapatıp 10 saniye dinlendir.',
    'Boynunu sağa sola yavaşça çevir, çeneni göğsüne yaklaştır.',
    'Bileklerini ve parmaklarını gevşet, ellerini silkele.',
    'Pencereden dışarı bak. Gökyüzünü gördün mü?'
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Yüksek DPI ekranlarda bulanık görünmesin
try {
    Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class RahatNative
{
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
}
'@ -ErrorAction Stop
    [void][RahatNative]::SetProcessDPIAware()
}
catch { }

[System.Windows.Forms.Application]::EnableVisualStyles()

# Aynı anda iki Rahat açılmasın
$createdNew = $false
$script:Mutex = New-Object System.Threading.Mutex($true, 'Local\Rahat.Windows.Panel', [ref]$createdNew)
if (-not $createdNew) {
    [void][System.Windows.Forms.MessageBox]::Show(
        'Rahat zaten çalışıyor. Sağ alttaki bildirim alanındaki simgesine bakabilirsin.',
        $script:AppName, 'OK', 'Information')
    exit
}

# ---------------------------------------------------------------------
#  YARDIMCI FONKSİYONLAR
# ---------------------------------------------------------------------

function Write-Log {
    param([string]$Message)
    $txtLog.AppendText($Message + "`r`n")
}

function Format-Size {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return ('{0:N0} B' -f $Bytes)
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-Action {
    param([string]$Text)
    $r = [System.Windows.Forms.MessageBox]::Show($Text, $script:AppName, 'YesNo', 'Question')
    return ($r -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Invoke-Action {
    param([string]$Title, [scriptblock]$Body)
    $tabs.Enabled = $false
    $form.UseWaitCursor = $true
    Write-Log ('> ' + $Title)
    try {
        & $Body | Out-Null
    }
    catch {
        Write-Log ('  Hata: ' + $_.Exception.Message)
    }
    finally {
        try {
            $form.UseWaitCursor = $false
            $tabs.Enabled = $true
            Write-Log ''
        }
        catch { }
    }
}

function Get-SummaryText {
    $parts = @()
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $up = [datetime]::Now - $os.LastBootUpTime
        $parts += $os.Caption.Trim()
        $parts += ('RAM boş: {0:N1} / {1:N1} GB' -f ($os.FreePhysicalMemory / 1MB), ($os.TotalVisibleMemorySize / 1MB))
        $parts += ('Açık kalma: {0} gün {1} sa' -f $up.Days, $up.Hours)
    }
    catch {
        $parts += 'Sistem bilgisi okunamadı'
    }
    try {
        $sys = $env:SystemDrive
        $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $sys + "'") -ErrorAction Stop
        $parts += ('{0} boş: {1} / {2}' -f $sys, (Format-Size $d.FreeSpace), (Format-Size $d.Size))
    }
    catch { }
    $adminText = 'hayır'
    if (Test-IsAdmin) { $adminText = 'evet' }
    $parts += ('Yönetici: ' + $adminText)
    return ($parts -join '   •   ')
}

# ---------------------------------------------------------------------
#  İŞLEMLER (Temizlik ve Onarım sekmesi)
# ---------------------------------------------------------------------

function Invoke-CleanTemp {
    $cutoff = [datetime]::Now.AddDays(-1)
    $paths = @($env:TEMP)
    if (Test-IsAdmin) { $paths += (Join-Path $env:windir 'Temp') }
    $freed = [double]0
    $deleted = 0
    $skipped = 0
    foreach ($p in $paths) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        Write-Log ('  Taranıyor: ' + $p)
        $files = @(Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt $cutoff })
        $n = 0
        foreach ($f in $files) {
            $n++
            if ($n % 100 -eq 0) { [System.Windows.Forms.Application]::DoEvents() }
            try {
                $size = $f.Length
                Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                $freed += $size
                $deleted++
            }
            catch {
                $skipped++
            }
        }
    }
    Write-Log ('  Silinen dosya: {0}   •   Boşalan alan: {1}   •   Atlanan (kullanımda): {2}' -f $deleted, (Format-Size $freed), $skipped)
    Write-Log '  Not: Yalnızca 1 günden eski dosyalar silinir; açık programların dosyalarına dokunulmaz.'
    if (-not (Test-IsAdmin)) {
        Write-Log '  İpucu: Rahat''ı yönetici olarak açarsan Windows''un kendi Temp klasörü de temizlenir.'
    }
}

function Invoke-EmptyRecycle {
    if (-not (Confirm-Action 'Geri dönüşüm kutusundaki her şey kalıcı olarak silinecek. Devam edilsin mi?')) {
        Write-Log '  Vazgeçildi.'
        return
    }
    try {
        Clear-RecycleBin -Force -ErrorAction Stop
        Write-Log '  Geri dönüşüm kutusu boşaltıldı.'
    }
    catch {
        Write-Log ('  Boşaltılamadı (kutu zaten boş olabilir): ' + $_.Exception.Message)
    }
}

function Invoke-NetTest {
    $ipOk = $false
    $ms = 0
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $iar = $client.BeginConnect('1.1.1.1', 443, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne(2500, $false)) {
            try {
                $client.EndConnect($iar)
                $ipOk = $client.Connected
            }
            catch { $ipOk = $false }
        }
        $ms = $sw.ElapsedMilliseconds
    }
    catch { $ipOk = $false }
    finally { $client.Close() }

    if ($ipOk) { Write-Log ('  İnternete erişim: VAR ({0} ms)' -f $ms) }
    else { Write-Log '  İnternete erişim: YOK' }

    $dnsOk = $false
    try {
        $task = [System.Net.Dns]::GetHostAddressesAsync('www.microsoft.com')
        if ($task.Wait(4000)) { $dnsOk = ($task.Result.Count -gt 0) }
    }
    catch { $dnsOk = $false }

    if ($dnsOk) { Write-Log '  DNS (site adını çözme): ÇALIŞIYOR' }
    else { Write-Log '  DNS (site adını çözme): ÇALIŞMIYOR' }

    if ($ipOk -and $dnsOk) {
        Write-Log '  Her şey yolunda görünüyor. Sorun tek bir sitedeyse o sitenin kendisinde olabilir.'
    }
    elseif ($ipOk -and -not $dnsOk) {
        Write-Log '  Öneri: "DNS önbelleğini temizle" düğmesini dene. Olmazsa modemi kapatıp açmayı dene.'
    }
    else {
        Write-Log '  Öneri: Wi-Fi veya kablo bağlantını ve modemi kontrol et, sonra bilgisayarı yeniden başlat.'
    }
}

function Invoke-FlushDns {
    & ipconfig.exe /flushdns 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Log '  DNS önbelleği temizlendi.'
    }
    else {
        Write-Log '  Temizlenemedi. Bu işlem yönetici izni ister: "Yönetici olarak yeniden başlat" düğmesini kullan.'
    }
}

function Switch-ExplorerSetting {
    param([string]$Name, [int]$OnValue, [int]$OffValue, [string]$OnText, [string]$OffText)
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $cur = (Get-ItemProperty -Path $key -Name $Name -ErrorAction SilentlyContinue).$Name
    if ($cur -eq $OnValue) {
        $new = $OffValue
        $msg = $OffText
    }
    else {
        $new = $OnValue
        $msg = $OnText
    }
    Set-ItemProperty -Path $key -Name $Name -Value $new -Type DWord
    Write-Log ('  ' + $msg)
    Write-Log '  Açık klasör pencerelerinde F5''e bas (ya da Gezgin''i yeniden başlat); değişiklik görünür.'
}

function Invoke-RestartExplorer {
    if (-not (Confirm-Action 'Dosya Gezgini yeniden başlatılacak. Açık klasör pencereleri kapanır ve masaüstü bir an kaybolabilir. Devam edilsin mi?')) {
        Write-Log '  Vazgeçildi.'
        return
    }
    Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 1200
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process -FilePath 'explorer.exe'
    }
    Write-Log '  Dosya Gezgini yeniden başlatıldı.'
}

function Invoke-Summary {
    Write-Log ('  ' + (Get-SummaryText))
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $up = [datetime]::Now - $os.LastBootUpTime
        if ($up.Days -ge 7) {
            Write-Log ('  Öneri: Bilgisayarın {0} gündür yeniden başlatılmadı. Yeniden başlatmak yavaşlık ve takılmaların çoğunu çözer.' -f $up.Days)
        }
        $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $env:SystemDrive + "'") -ErrorAction Stop
        if ($d.Size -gt 0 -and (($d.FreeSpace / $d.Size) -lt 0.10)) {
            Write-Log '  Uyarı: Sistem diskinin %10''dan azı boş. "Geçici dosyaları temizle" düğmesini ve Kısayollar sekmesindeki "Depolama"yı dene.'
        }
        if (($os.FreePhysicalMemory / $os.TotalVisibleMemorySize) -lt 0.15) {
            Write-Log '  Uyarı: Bellek (RAM) doluya yakın. Kullanmadığın programları ve tarayıcı sekmelerini kapatmak rahatlatır.'
        }
    }
    catch { }
}

function Restart-AsAdmin {
    $self = $PSCommandPath
    try {
        if ($self -and (Test-Path -LiteralPath $self)) {
            $argList = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $self + '"'
            Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs -ErrorAction Stop
        }
        else {
            $exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
            Start-Process -FilePath $exe -Verb RunAs -ErrorAction Stop
        }
        $script:ReallyExit = $true
        $form.Close()
    }
    catch {
        Write-Log '  Yönetici izni verilmedi veya yeniden başlatılamadı.'
    }
}

# ---------------------------------------------------------------------
#  MOLA HATIRLATICI
# ---------------------------------------------------------------------

function Show-BreakNotice {
    $tip = Get-Random -InputObject $script:BreakTips
    $script:Tray.ShowBalloonTip(10000, 'Mola zamanı', $tip, [System.Windows.Forms.ToolTipIcon]::Info)
    [System.Media.SystemSounds]::Asterisk.Play()
    Write-Log ('[{0:HH:mm}] Mola zamanı: {1}' -f [datetime]::Now, $tip)
}

function Update-BreakTimer {
    if (-not $script:BreakActive) { return }
    $left = $script:NextBreak - [datetime]::Now
    if ($left.TotalSeconds -le 0) {
        Show-BreakNotice
        $script:NextBreak = [datetime]::Now.AddMinutes([double]$numMinutes.Value)
        $left = $script:NextBreak - [datetime]::Now
    }
    $lblCountdown.Text = ('Sonraki mola: {0:00}:{1:00}' -f [int][math]::Floor($left.TotalMinutes), $left.Seconds)
}

function Invoke-BreathPaint {
    param($e)
    $g = $e.Graphics
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $elapsed = ([datetime]::Now - $script:BreathStart).TotalSeconds
    $t = $elapsed % 12
    if ($t -lt 4) {
        $phase = 'Nefes al'
        $p = $t / 4
    }
    elseif ($t -lt 6) {
        $phase = 'Tut'
        $p = 1.0
    }
    else {
        $phase = 'Nefes ver'
        $p = 1 - (($t - 6) / 6)
    }
    $ease = (1 - [math]::Cos($p * [math]::PI)) / 2
    $r = 45 + 115 * $ease
    $cx = 220
    $cy = 190

    $glow = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(60, 120, 220, 205))
    $g.FillEllipse($glow, [single]($cx - $r - 14), [single]($cy - $r - 14), [single](2 * $r + 28), [single](2 * $r + 28))
    $glow.Dispose()
    $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(190, 94, 200, 190))
    $g.FillEllipse($brush, [single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
    $brush.Dispose()

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center

    $big = New-Object System.Drawing.Font('Segoe UI', 24, [System.Drawing.FontStyle]::Bold)
    $rect1 = New-Object System.Drawing.RectangleF(0, 360, 440, 50)
    $g.DrawString($phase, $big, [System.Drawing.Brushes]::White, $rect1, $sf)
    $big.Dispose()

    $leftSec = [math]::Max(0, [int][math]::Ceiling(60 - $elapsed))
    $small = New-Object System.Drawing.Font('Segoe UI', 11)
    $rect2 = New-Object System.Drawing.RectangleF(0, 415, 440, 30)
    $g.DrawString(('Kalan: {0} sn' -f $leftSec), $small, [System.Drawing.Brushes]::LightGray, $rect2, $sf)
    $small.Dispose()
    $sf.Dispose()
}

function Show-Breathing {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Nefes egzersizi'
    $f.ClientSize = New-Object System.Drawing.Size(440, 470)
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.ShowInTaskbar = $false
    $f.BackColor = [System.Drawing.Color]::FromArgb(22, 44, 56)
    $dbl = $f.GetType().GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance,NonPublic')
    if ($dbl) { $dbl.SetValue($f, $true, $null) }

    $script:BreathForm = $f
    $script:BreathStart = [datetime]::Now
    $f.Add_Paint({ Invoke-BreathPaint $args[1] })

    $script:BreathTimer = New-Object System.Windows.Forms.Timer
    $script:BreathTimer.Interval = 40
    $script:BreathTimer.Add_Tick({
            if (([datetime]::Now - $script:BreathStart).TotalSeconds -ge 60) {
                $script:BreathTimer.Stop()
                $script:BreathForm.Close()
            }
            else {
                $script:BreathForm.Invalidate()
            }
        })
    $f.Add_FormClosed({
            $script:BreathTimer.Stop()
            $script:BreathTimer.Dispose()
        })
    $script:BreathTimer.Start()
    [void]$f.ShowDialog($form)
    $f.Dispose()
    Write-Log 'Nefes egzersizi bitti. Umarım biraz rahatlamışsındır.'
}

# ---------------------------------------------------------------------
#  ARAYÜZ
# ---------------------------------------------------------------------

$form = New-Object System.Windows.Forms.Form
$form.Text = $script:AppName + ' - Windows için rahatlık paneli'
$form.ClientSize = New-Object System.Drawing.Size(820, 760)
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi

# Ana yerleşim: üst başlık / sekmeler / günlük
$root = New-Object System.Windows.Forms.TableLayoutPanel
$root.Dock = [System.Windows.Forms.DockStyle]::Fill
$root.ColumnCount = 1
$root.RowCount = 3
[void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 96)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 150)))
$form.Controls.Add($root)

# Başlık
$header = New-Object System.Windows.Forms.Panel
$header.Dock = [System.Windows.Forms.DockStyle]::Fill
$header.Margin = New-Object System.Windows.Forms.Padding(0)
$header.BackColor = [System.Drawing.Color]::FromArgb(31, 94, 104)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'Rahat'
$lblTitle.Font = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = [System.Drawing.Color]::White
$lblTitle.Location = New-Object System.Drawing.Point(16, 6)
$lblTitle.Size = New-Object System.Drawing.Size(140, 36)
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = ('Windows''u rahatlatan küçük yardımcı   •   v' + $script:Version)
$lblSub.ForeColor = [System.Drawing.Color]::FromArgb(200, 235, 232)
$lblSub.Location = New-Object System.Drawing.Point(160, 16)
$lblSub.Size = New-Object System.Drawing.Size(640, 24)
$header.Controls.Add($lblSub)

$lblSummary = New-Object System.Windows.Forms.Label
$lblSummary.Text = 'Bilgisayarın okunuyor...'
$lblSummary.Font = New-Object System.Drawing.Font('Segoe UI', 9)
$lblSummary.ForeColor = [System.Drawing.Color]::White
$lblSummary.Location = New-Object System.Drawing.Point(16, 48)
$lblSummary.Size = New-Object System.Drawing.Size(790, 40)
$header.Controls.Add($lblSummary)
$root.Controls.Add($header, 0, 0)

# Sekmeler
$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Dock = [System.Windows.Forms.DockStyle]::Fill
$tabs.Margin = New-Object System.Windows.Forms.Padding(8, 8, 8, 0)
$root.Controls.Add($tabs, 0, 1)

# Günlük
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(246, 248, 248)
$txtLog.Dock = [System.Windows.Forms.DockStyle]::Fill
$txtLog.Margin = New-Object System.Windows.Forms.Padding(8)
$root.Controls.Add($txtLog, 0, 2)

function New-FlowPanel {
    param([bool]$Vertical)
    $p = New-Object System.Windows.Forms.FlowLayoutPanel
    $p.Dock = [System.Windows.Forms.DockStyle]::Fill
    $p.AutoScroll = $true
    $p.Padding = New-Object System.Windows.Forms.Padding(10)
    if ($Vertical) {
        $p.FlowDirection = [System.Windows.Forms.FlowDirection]::TopDown
        $p.WrapContents = $false
    }
    else {
        $p.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
        $p.WrapContents = $true
    }
    return $p
}

function Add-ActionRow {
    param($Parent, [string]$Title, [string]$Desc, [scriptblock]$Body)
    $row = New-Object System.Windows.Forms.Panel
    $row.Size = New-Object System.Drawing.Size(740, 52)
    $row.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 2)

    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $Title
    $btn.Location = New-Object System.Drawing.Point(4, 4)
    $btn.Size = New-Object System.Drawing.Size(270, 44)
    $btn.Tag = @{ Title = $Title; Body = $Body }
    $btn.Add_Click({
            $info = $args[0].Tag
            Invoke-Action -Title $info.Title -Body $info.Body
        })

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $Desc
    $lbl.Location = New-Object System.Drawing.Point(284, 4)
    $lbl.Size = New-Object System.Drawing.Size(450, 44)
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $lbl.ForeColor = [System.Drawing.Color]::FromArgb(85, 85, 85)
    $lbl.Font = New-Object System.Drawing.Font('Segoe UI', 9)

    $row.Controls.Add($btn)
    $row.Controls.Add($lbl)
    $Parent.Controls.Add($row)
    return $btn
}

function Set-Placement {
    param($Control, $Parent, [int]$X, [int]$Y, [int]$W, [int]$H)
    $Control.Location = New-Object System.Drawing.Point($X, $Y)
    $Control.Size = New-Object System.Drawing.Size($W, $H)
    $Parent.Controls.Add($Control)
}

# --- Sekme 1: Temizlik ve Onarım
$tabClean = New-Object System.Windows.Forms.TabPage
$tabClean.Text = 'Temizlik ve Onarım'
$flowClean = New-FlowPanel $true
$tabClean.Controls.Add($flowClean)

[void](Add-ActionRow $flowClean 'Geçici dosyaları temizle' 'Temp klasöründeki 1 günden eski dosyaları siler. Açık programların dosyalarına dokunmaz.' { Invoke-CleanTemp })
[void](Add-ActionRow $flowClean 'Geri dönüşüm kutusunu boşalt' 'Kutudaki her şeyi kalıcı olarak siler. Önce sana sorar.' { Invoke-EmptyRecycle })
[void](Add-ActionRow $flowClean 'İnternet bağlantısını test et' 'İnternete ve DNS''e erişimi kontrol eder, sorun varsa ne yapacağını söyler.' { Invoke-NetTest })
[void](Add-ActionRow $flowClean 'DNS önbelleğini temizle' 'İnternet var ama siteler açılmıyorsa işe yarar. Yönetici izni gerekebilir.' { Invoke-FlushDns })
[void](Add-ActionRow $flowClean 'Dosya uzantılarını göster / gizle' 'fatura.pdf.exe gibi sahte dosyaları fark etmeni sağlar. Her basışta aç/kapat.' {
        Switch-ExplorerSetting -Name 'HideFileExt' -OnValue 0 -OffValue 1 `
            -OnText 'Dosya uzantıları artık GÖRÜNÜYOR (.pdf, .exe, ...).' `
            -OffText 'Dosya uzantıları gizlendi.'
    })
[void](Add-ActionRow $flowClean 'Gizli dosyaları göster / gizle' 'Gizli klasörleri görünür yapar veya tekrar gizler. Her basışta aç/kapat.' {
        Switch-ExplorerSetting -Name 'Hidden' -OnValue 1 -OffValue 2 `
            -OnText 'Gizli dosyalar artık GÖRÜNÜYOR.' `
            -OffText 'Gizli dosyalar tekrar gizlendi.'
    })
[void](Add-ActionRow $flowClean 'Dosya Gezgini''ni yeniden başlat' 'Görev çubuğu veya masaüstü donduysa çözer. Açık klasör pencereleri kapanır.' { Invoke-RestartExplorer })
[void](Add-ActionRow $flowClean 'Bilgisayarımın durumu' 'RAM, disk, açık kalma süresi ve akıllı öneriler.' { Invoke-Summary })
$script:BtnAdmin = Add-ActionRow $flowClean 'Yönetici olarak yeniden başlat' 'DNS temizleme ve Windows Temp temizliği için gerekir. Windows izin sorar.' { Restart-AsAdmin }
if (Test-IsAdmin) {
    $script:BtnAdmin.Text = 'Yönetici olarak çalışıyor'
    $script:BtnAdmin.Enabled = $false
}
$tabs.TabPages.Add($tabClean)

# --- Sekme 2: Kısayollar
$tabLinks = New-Object System.Windows.Forms.TabPage
$tabLinks.Text = 'Kısayollar'
$flowLinks = New-FlowPanel $false
$tabLinks.Controls.Add($flowLinks)

$shortcuts = @(
    @{ Title = 'Görev Yöneticisi'; Target = 'taskmgr.exe' },
    @{ Title = 'Windows Update'; Target = 'ms-settings:windowsupdate' },
    @{ Title = 'Başlangıç uygulamaları'; Target = 'ms-settings:startupapps' },
    @{ Title = 'Depolama (disk alanı)'; Target = 'ms-settings:storagesense' },
    @{ Title = 'Yüklü uygulamalar'; Target = 'ms-settings:appsfeatures' },
    @{ Title = 'Ağ bağlantıları'; Target = 'ncpa.cpl' },
    @{ Title = 'Güç seçenekleri'; Target = 'powercfg.cpl' },
    @{ Title = 'Ses ayarları'; Target = 'ms-settings:sound' },
    @{ Title = 'Ekran ayarları'; Target = 'ms-settings:display' },
    @{ Title = 'Aygıt Yöneticisi'; Target = 'devmgmt.msc' },
    @{ Title = 'Disk Yönetimi'; Target = 'diskmgmt.msc' },
    @{ Title = 'Yazıcılar ve tarayıcılar'; Target = 'ms-settings:printers' }
)
foreach ($s in $shortcuts) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $s.Title
    $b.Size = New-Object System.Drawing.Size(230, 46)
    $b.Margin = New-Object System.Windows.Forms.Padding(5)
    $b.Tag = $s
    $b.Add_Click({
            $t = $args[0].Tag
            try {
                Start-Process -FilePath $t.Target -ErrorAction Stop
                Write-Log ('Açıldı: ' + $t.Title)
            }
            catch {
                Write-Log ('Açılamadı: ' + $t.Title + ' - ' + $_.Exception.Message)
            }
        })
    $flowLinks.Controls.Add($b)
}
$tabs.TabPages.Add($tabLinks)

# --- Sekme 3: Mola ve Nefes
$tabBreak = New-Object System.Windows.Forms.TabPage
$tabBreak.Text = 'Mola ve Nefes'

$lblBreakInfo = New-Object System.Windows.Forms.Label
$lblBreakInfo.Text = "Uzun süre ekrana bakmak gözleri, boynu ve sırtı yorar. 20-20-20 kuralı:`r`nher 20 dakikada bir, 20 saniye boyunca yaklaşık 6 metre uzağa bak.`r`nRahat, zamanı gelince seni nazikçe uyarır."
Set-Placement $lblBreakInfo $tabBreak 16 14 740 70

$lblEvery = New-Object System.Windows.Forms.Label
$lblEvery.Text = 'Kaç dakikada bir hatırlatayım?'
$lblEvery.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
Set-Placement $lblEvery $tabBreak 16 98 260 28

$numMinutes = New-Object System.Windows.Forms.NumericUpDown
$numMinutes.Minimum = 1
$numMinutes.Maximum = 180
$numMinutes.Value = 20
Set-Placement $numMinutes $tabBreak 282 98 80 28

$lblMinUnit = New-Object System.Windows.Forms.Label
$lblMinUnit.Text = 'dakika'
$lblMinUnit.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
Set-Placement $lblMinUnit $tabBreak 370 98 100 28

$btnBreak = New-Object System.Windows.Forms.Button
$btnBreak.Text = 'Mola hatırlatıcısını başlat'
Set-Placement $btnBreak $tabBreak 16 146 270 44

$lblCountdown = New-Object System.Windows.Forms.Label
$lblCountdown.Text = 'Hatırlatıcı kapalı'
$lblCountdown.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$lblCountdown.ForeColor = [System.Drawing.Color]::FromArgb(31, 94, 104)
$lblCountdown.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
Set-Placement $lblCountdown $tabBreak 300 146 440 44

$btnTest = New-Object System.Windows.Forms.Button
$btnTest.Text = 'Örnek bildirimi göster'
Set-Placement $btnTest $tabBreak 16 202 270 44

$lblTestDesc = New-Object System.Windows.Forms.Label
$lblTestDesc.Text = 'Mola bildiriminin nasıl göründüğünü hemen gör.'
$lblTestDesc.ForeColor = [System.Drawing.Color]::FromArgb(85, 85, 85)
$lblTestDesc.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
Set-Placement $lblTestDesc $tabBreak 300 202 440 44

$btnBreath = New-Object System.Windows.Forms.Button
$btnBreath.Text = '1 dakikalık nefes egzersizi'
Set-Placement $btnBreath $tabBreak 16 258 270 44

$lblBreathDesc = New-Object System.Windows.Forms.Label
$lblBreathDesc.Text = '4 sn nefes al, 2 sn tut, 6 sn ver. Daireyi izle ve ritmi yakala.'
$lblBreathDesc.ForeColor = [System.Drawing.Color]::FromArgb(85, 85, 85)
$lblBreathDesc.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
Set-Placement $lblBreathDesc $tabBreak 300 258 440 44

$lblTrayHint = New-Object System.Windows.Forms.Label
$lblTrayHint.Text = 'İpucu: Hatırlatıcı açıkken pencereyi kapatırsan Rahat sağ alttaki simgede çalışmaya devam eder. Tamamen çıkmak için simgeye sağ tıkla.'
$lblTrayHint.ForeColor = [System.Drawing.Color]::FromArgb(85, 85, 85)
$lblTrayHint.Font = New-Object System.Drawing.Font('Segoe UI', 9)
Set-Placement $lblTrayHint $tabBreak 16 330 740 44
$tabs.TabPages.Add($tabBreak)

# --- Bildirim alanı simgesi
$script:Tray = New-Object System.Windows.Forms.NotifyIcon
$script:Tray.Icon = [System.Drawing.SystemIcons]::Application
$script:Tray.Text = $script:AppName
$script:Tray.Visible = $true
$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miOpen = $trayMenu.Items.Add('Rahat''ı aç')
$miExit = $trayMenu.Items.Add('Çık')
$script:Tray.ContextMenuStrip = $trayMenu

function Show-MainWindow {
    $form.Show()
    $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
    [void]$form.Activate()
}
$miOpen.Add_Click({ Show-MainWindow })
$miExit.Add_Click({
        $script:ReallyExit = $true
        $form.Close()
    })
$script:Tray.Add_DoubleClick({ Show-MainWindow })

# --- Zamanlayıcı
$script:Timer = New-Object System.Windows.Forms.Timer
$script:Timer.Interval = 1000
$script:Timer.Add_Tick({ Update-BreakTimer })

# --- Olaylar
$btnBreak.Add_Click({
        if ($script:BreakActive) {
            $script:BreakActive = $false
            $script:Timer.Stop()
            $btnBreak.Text = 'Mola hatırlatıcısını başlat'
            $lblCountdown.Text = 'Hatırlatıcı kapalı'
            Write-Log 'Mola hatırlatıcısı durduruldu.'
        }
        else {
            $script:BreakActive = $true
            $script:NextBreak = [datetime]::Now.AddMinutes([double]$numMinutes.Value)
            $script:Timer.Start()
            $btnBreak.Text = 'Mola hatırlatıcısını durdur'
            Update-BreakTimer
            Write-Log ('Mola hatırlatıcısı başladı: her {0} dakikada bir.' -f $numMinutes.Value)
        }
    })

$numMinutes.Add_ValueChanged({
        if ($script:BreakActive) {
            $script:NextBreak = [datetime]::Now.AddMinutes([double]$numMinutes.Value)
        }
    })

$btnTest.Add_Click({ Show-BreakNotice })
$btnBreath.Add_Click({ Show-Breathing })

$form.Add_FormClosing({
        param($sender, $e)
        if ($script:BreakActive -and -not $script:ReallyExit -and $e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing) {
            $e.Cancel = $true
            $form.Hide()
            $script:Tray.ShowBalloonTip(4000, 'Rahat arka planda çalışıyor', 'Mola hatırlatıcısı açık. Çıkmak için simgeye sağ tıkla.', [System.Windows.Forms.ToolTipIcon]::Info)
        }
    })

$form.Add_FormClosed({
        $script:Timer.Stop()
        $script:Tray.Visible = $false
        $script:Tray.Dispose()
    })

$form.Add_Shown({
        $lblSummary.Text = Get-SummaryText
        Write-Log 'Merhaba! Rahat hazır. Bir sekme seç ve düğmeye bas; her işlem burada açıkça yazılır.'
        Write-Log ''
    })

[System.Windows.Forms.Application]::Run($form)
