# P7 runner: every brave-and-cold/tests/test_*.gd, one at a time (never in parallel).
# - Records the real exit code (Start-Process -PassThru loses it unless the handle is opened) and counts a
#   non-zero exit as a failure (test_tree_diversity failed silently for weeks: exit 1, no FAIL line).
# - Tests that need real renderer storage run windowed (minimised): $Rendered.
# - -Fast runs the quick set (< 10 min) for iteration; the full set stays the gate before a commit.
# Summary -> shots/script_tests.txt, last line "RESULT bad=<n> of <m>".
# Usage: powershell -File tools\run_script_tests_v2.ps1 [-Fast] [-Only test_a,test_b] [-TimeoutS 600]
param([string[]]$Only = @(), [int]$TimeoutS = 600, [switch]$Fast)
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ -ne '' })
$g = 'C:\Users\parst\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$root = Split-Path $PSScriptRoot -Parent
$P = Join-Path $root 'brave-and-cold'
$S = Join-Path $root 'shots\script_tests'
New-Item -ItemType Directory -Force $S | Out-Null
$sum = Join-Path $root 'shots\script_tests.txt'
Remove-Item $sum -ea 0
$Rendered = @('test_tree_diversity','test_perf_budget','test_infected_perimeter')
$FastSet = @('test_npc_roster','test_arms_h1','test_support_sight','test_render_res','test_view_reach','test_s17_ui','test_viewmodel','test_viewmodel_p1','test_color_grade','test_atmosphere','test_weather_wx1',
  'test_save_isolation','test_smoke_newgame','test_forest_f1','test_menu_diorama','test_menu_music','test_main_menu',
  'test_environment_detail','test_hands_lights_w8','test_weapon_kit_v3','test_viewmodel_wall','test_hand_drift','test_sim_lod','test_perf_budget','test_step_cadence')
$tests = Get-ChildItem (Join-Path $P 'tests') -Filter 'test_*.gd' | Sort-Object Name
$bad = 0; $ran = 0
foreach ($t in $tests) {
  $n = $t.BaseName
  if ($Only.Count -gt 0 -and $Only -notcontains $n) { continue }
  if ($Fast -and $FastSet -notcontains $n) { continue }
  $log = Join-Path $S "$n.log"; $err = Join-Path $S "$n.err"
  $t0 = Get-Date
  $args0 = @('--path', $P, '--script', "res://tests/$($t.Name)")
  if ($Rendered -notcontains $n) { $args0 = @('--headless') + $args0 }
  $pr = Start-Process $g -ArgumentList $args0 -RedirectStandardOutput $log -RedirectStandardError $err -PassThru -WindowStyle $(if ($Rendered -contains $n) {'Minimized'} else {'Hidden'})
  $null = $pr.Handle   # keeps ExitCode readable after the wait
  if (-not $pr.WaitForExit($TimeoutS * 1000)) {
    Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq $pr.Id } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ea 0 }
    Stop-Process -Id $pr.Id -Force -ea 0; $code = 'TIMEOUT'
  } else { $pr.WaitForExit(); $code = $pr.ExitCode }
  $all = @(Get-Content $log, $err -ea 0)
  $fails = @($all | Select-String -Pattern '\bFAIL' -CaseSensitive).Count
  $errs = @($all | Select-String -Pattern 'SCRIPT ERROR|Parse Error' -CaseSensitive).Count
  $secs = [int]((Get-Date) - $t0).TotalSeconds
  $isbad = ($code -ne 0) -or ($fails -gt 0) -or ($errs -gt 0)
  if ($isbad) { $bad++ }; $ran++
  $line = '{0,-34} exit={1,-7} FAIL={2,-3} SCRIPT_ERR={3,-3} {4,4}s {5}' -f $n, $code, $fails, $errs, $secs, $(if ($isbad) {'BAD'} else {''})
  Add-Content $sum $line
}
Add-Content $sum "RESULT bad=$bad of $ran"
Add-Content $sum 'done'
