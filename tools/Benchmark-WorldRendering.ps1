param(
	[ValidatePattern('^\d+x\d+$')]
	[string]$Resolution = '1920x1080',
	[ValidateRange(1, 5)]
	[int]$Runs = 2,
	[string]$GodotExe = (Join-Path $PSScriptRoot '..\..\..\build\godot\Godot_v4.7.2-stable_win64_console.exe')
)

$ErrorActionPreference = 'Stop'
$worktree = Split-Path -Parent $PSScriptRoot
$project = Join-Path $worktree 'godot-cove'
$runtime = Join-Path $worktree '.runtime'
$roaming = Join-Path $runtime 'roaming'
$local = Join-Path $runtime 'local'
$runTag = Get-Date -Format 'yyyyMMdd-HHmmss'
New-Item -ItemType Directory -Force -Path $roaming, $local | Out-Null

if (-not (Test-Path -LiteralPath $GodotExe)) {
	throw "Godot executable not found: $GodotExe"
}

$previousAppData = $env:APPDATA
$previousLocalAppData = $env:LOCALAPPDATA
$env:APPDATA = $roaming
$env:LOCALAPPDATA = $local
try {
	$results = @()
	foreach ($run in 1..$Runs) {
		foreach ($mode in @('baseline', 'optimized')) {
			$log = Join-Path $runtime "world-render-$runTag-$Resolution-$mode-$run.log"
			$userArgs = @('--title-loading', "--profile-resolution=$Resolution", '--profile-pose=downtown')
			if ($mode -eq 'baseline') { $userArgs += '--no-world-box-batching' }
			& $GodotExe --path $project --rendering-method gl_compatibility --script res://tests/audit_performance_issue_158.gd -- @userArgs *> $log
			if ($LASTEXITCODE -ne 0) { throw "Godot returned $LASTEXITCODE. See $log" }
			if (Select-String -LiteralPath $log -Pattern 'AUDIT_REJECTED|SCRIPT ERROR|Parse Error' -Quiet) {
				throw "The performance audit rejected the run. See $log"
			}
			$setupLine = Select-String -LiteralPath $log -Pattern '^AUDIT_SETUP ' | Select-Object -Last 1
			$resultLine = Select-String -LiteralPath $log -Pattern '^AUDIT_RESULT ' | Select-Object -Last 1
			if ($null -eq $setupLine -or $null -eq $resultLine) {
				throw "The performance audit did not complete. See $log"
			}
			$expectedWindow = $Resolution -replace 'x', ', '
			$expectedViewport = ($Resolution -replace 'x', '.0, ') + '.0'
			if ($setupLine.Line -notmatch "window_size=\($expectedWindow\).*viewport=\($expectedViewport\).*vsync=0") {
				throw "The run did not use the requested physical viewport or disable VSync. See $log"
			}
			$values = @{}
			foreach ($match in [regex]::Matches($resultLine.Line, '([a-z0-9_]+)=([0-9.]+)')) {
				$values[$match.Groups[1].Value] = [double]$match.Groups[2].Value
			}
			$results += [PSCustomObject]@{
				Run = $run
				Mode = $mode
				AverageFPS = $values.average_fps
				MedianMs = $values.median_ms
				P95Ms = $values.p95_ms
				Draws = $values.draws_median
				Nodes = $values.nodes
				RamMB = $values.ram_mb
				Log = $log
			}
		}
	}
	$results | Format-Table -AutoSize
	$baseline = @($results | Where-Object Mode -eq 'baseline' | ForEach-Object MedianMs | Sort-Object)
	$optimized = @($results | Where-Object Mode -eq 'optimized' | ForEach-Object MedianMs | Sort-Object)
	[PSCustomObject]@{
		Resolution = $Resolution
		BaselineMedianMs = ($baseline | Measure-Object -Average).Average
		OptimizedMedianMs = ($optimized | Measure-Object -Average).Average
		FrameTimeChangePercent = 100.0 * (($optimized | Measure-Object -Average).Average - ($baseline | Measure-Object -Average).Average) / (($baseline | Measure-Object -Average).Average)
		BaselineDraws = ($results | Where-Object Mode -eq 'baseline' | Measure-Object Draws -Average).Average
		OptimizedDraws = ($results | Where-Object Mode -eq 'optimized' | Measure-Object Draws -Average).Average
		BaselineNodes = ($results | Where-Object Mode -eq 'baseline' | Measure-Object Nodes -Average).Average
		OptimizedNodes = ($results | Where-Object Mode -eq 'optimized' | Measure-Object Nodes -Average).Average
	} | Format-List
}
finally {
	$env:APPDATA = $previousAppData
	$env:LOCALAPPDATA = $previousLocalAppData
}
