# Copyright: Antonio Alcazar Ruiz 2026
# Hook Notification de Claude Code, en segundo plano: un sonido y un aviso de Windows cuando Claude espera a la persona (un permiso,
# una respuesta o un dato). Dice en que carpeta y que espera, no el texto del aviso: podria llevar algo privado a la pantalla.
# No necesita MiGuguel en marcha, no dice nada al agente y sale siempre con 0.
# Parametros: -SinSonido, -Segundos que dura el aviso y -Entrada (archivo con el JSON, para probarlo).
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [switch]$SinSonido,
    [int]$Segundos = 6,
    [string]$Entrada = ''
)
try {
    if ($Entrada) { $texto = [IO.File]::ReadAllText($Entrada, [Text.Encoding]::UTF8) }
    else { [Console]::InputEncoding = New-Object Text.UTF8Encoding $false; $texto = [Console]::In.ReadToEnd() }
    $evento = $texto | ConvertFrom-Json
    $que = switch ([string]$evento.notification_type) {
        'permission_prompt' { 'Necesita tu permiso para seguir.' }
        'idle_prompt' { 'Ha terminado y espera tu respuesta.' }
        'elicitation_dialog' { 'Te pide un dato.' }
        'agent_needs_input' { 'Un agente necesita tu respuesta.' }
        default { '' }
    }
    if (-not $que) { exit 0 }
    $donde = if ($evento.cwd) { Split-Path -Leaf ([string]$evento.cwd) } else { '' }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    if (-not $SinSonido) { [System.Media.SystemSounds]::Exclamation.Play() }
    $icono = New-Object System.Windows.Forms.NotifyIcon
    try {
        $icono.Icon = [System.Drawing.SystemIcons]::Information
        $icono.Visible = $true
        $icono.ShowBalloonTip($Segundos * 1000, ("Claude Code: $donde").TrimEnd(': '), $que, [System.Windows.Forms.ToolTipIcon]::Info)
        $fin = [DateTime]::UtcNow.AddSeconds($Segundos)
        while ([DateTime]::UtcNow -lt $fin) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
    } finally { $icono.Dispose() }
} catch { }
exit 0
