# Inspect the current PowerShell process ($PID)
Get-Process -Id $PID | Select-Object Name,
  # Address space reserved/mapped (looks huge on 64-bit .NET; not RAM used)
  @{n='VirtualMB';e={[math]::Round($_.VirtualMemorySize64 / 1MB, 1)}},
  # Pages currently in physical RAM (includes shared DLLs/libraries; 1MB = 1 MiB)
  @{n='WorkingSetMB';e={[math]::Round($_.WorkingSet64 / 1MB, 1)}}
