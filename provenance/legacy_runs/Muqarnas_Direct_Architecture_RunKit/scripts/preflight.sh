#!/usr/bin/env bash
set -u
printf 'Muqarnas direct architecture comparison preflight\n'
for c in git g++ make python3 python3.13 conda bsc gem5 docker; do
  if command -v "$c" >/dev/null 2>&1; then printf 'FOUND   %-10s %s\n' "$c" "$(command -v "$c")"; else printf 'MISSING %-10s\n' "$c"; fi
done
python3 --version 2>&1 || true
if command -v python3.13 >/dev/null 2>&1; then python3.13 --version; fi
printf '\nNetwork check (GitHub HTTPS): '
if curl -LIs --connect-timeout 4 https://github.com/maeri-project/FEATHER >/dev/null 2>&1; then echo OK; else echo 'NOT AVAILABLE from this machine'; fi
printf '\nInterpretation: missing tools are not simulation results. The smoke scripts will stop with an explanatory error rather than inventing results.\n'
