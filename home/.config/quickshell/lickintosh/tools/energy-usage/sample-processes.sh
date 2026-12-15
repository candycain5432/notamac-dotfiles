#!/usr/bin/env bash
set -uo pipefail

find /proc -maxdepth 2 -path '/proc/[0-9]*/exe' -printf '%h\t%l\n' 2>/dev/null | awk -F'\t' '
BEGIN {
    n = split("ps awk bash sh sleep grep cut nproc readlink basename cat sort head find dirname mktemp sample-processes.sh find-app-icon.sh gawk mawk", ex, " ")
    for (i = 1; i <= n; i++) skip[ex[i]] = 1
}
{
    dir = $1
    exe = $2
    line = ""
    if ((getline line < (dir "/comm")) <= 0) { close(dir "/comm"); next }
    close(dir "/comm")
    comm = line
    if (comm in skip) next

    line = ""
    if ((getline line < (dir "/stat")) <= 0) { close(dir "/stat"); next }
    close(dir "/stat")
    sub(/^.*\) /, "", line)
    split(line, f, " ")
    ticks = f[12] + f[13]

    name = exe
    sub(/ \(deleted\)$/, "", name)
    sub(/^.*\//, "", name)
    if (name == "") name = comm
    sub(/^\./, "", name)
    sub(/-wrapped$/, "", name)
    sub(/\.wrapped$/, "", name)
    if (name == "") name = "unknown"
    if (name in skip) next

    pss = 0
    swap = 0
    have = 0
    sm = dir "/smaps_rollup"
    while ((getline line < sm) > 0) {
        have = 1
        if (line ~ /^Pss:/) { split(line, p, " "); pss = p[2] }
        else if (line ~ /^SwapPss:/) { split(line, p, " "); swap = p[2] }
    }
    close(sm)
    if (!have) {
        st = dir "/status"
        while ((getline line < st) > 0) {
            if (line ~ /^VmRSS:/) { split(line, p, " "); pss = p[2] }
            else if (line ~ /^VmSwap:/) { split(line, p, " "); swap = p[2] }
        }
        close(st)
    }

    cpu[name] += ticks
    mem[name] += pss + 0
    sw[name] += swap + 0
}
END {
    for (k in cpu) printf "%s;%d;%d;%d\n", k, cpu[k], mem[k], sw[k]
}
'
