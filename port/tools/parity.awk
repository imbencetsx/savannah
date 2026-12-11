# PARITY.md's tables, rebuilt from the Swift app's files (see parity.sh).
#
# Inputs, in order: the plan (parity-plan.txt), the probes' mentions of
# Swift files ("Foo.swift<TAB>Tests/foo.py"), the inventory
# ("section<TAB>key<TAB>description") and the PARITY.md there is now.
# A row already in PARITY.md keeps everything a person wrote in it; only
# its description is read again from the file. A file with no row gets
# one, guessed from the plan. With mode=check nothing is written: a
# missing or stale row, a status that isn't one of the words, an
# `impossible` without its evidence, or totals out of date fail.
# Plain POSIX awk.

BEGIN { FS = "\t"; errors = 0; warnings = 0 }

function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function err(msg) { errors++; print "parity: " msg > "/dev/stderr" }
function warn(msg) { warnings++; if (verbose) print "parity: " msg > "/dev/stderr" }

function glob_re(g) {
    gsub(/\./, "\\.", g); gsub(/\*/, ".*", g); gsub(/\?/, ".", g)
    return "^" g "$"
}

# Plan lines: glob ;; goes to ;; linux ;; windows
FILENAME == planfile {
    if ($0 ~ /^#/ || $0 ~ /^[ \t]*$/) next
    n = split($0, p, / ;; /)
    plans++
    pre[plans] = glob_re(trim(p[1])); pgo[plans] = trim(p[2])
    plin[plans] = (n >= 3 ? trim(p[3]) : "todo"); pwin[plans] = (n >= 4 ? trim(p[4]) : "todo")
    if (pwin[plans] == "same") pwin[plans] = plin[plans]
    next
}

FILENAME == mentionfile {
    stem = $1; sub(/\.swift$/, "", stem)
    if (!((stem SUBSEP $2) in seenmention)) {
        seenmention[stem SUBSEP $2] = 1
        mentions[stem] = mentions[stem] (mentions[stem] == "" ? "" : " ") $2
    }
    next
}

FILENAME == invfile {
    sec = $1; key = $2
    inv[sec, key] = $3
    count[sec]++; order[sec, count[sec]] = key
    if (sec == "tests") { t = key; sub(/^.*\//, "", t); sub(/\.swift$/, "", t); testnamed[t] = key }
    if (sec == "probes") { t = key; sub(/^.*\//, "", t); probenamed[t] = key }
    next
}

# The PARITY.md there is now: its rows, by key, cell by cell.
FILENAME == mdfile {
    md[++mdlines] = $0
    if ($0 ~ /^<!-- parity:[a-z]+ -->$/) { block = $0; sub(/^<!-- parity:/, "", block); sub(/ -->$/, "", block); next }
    if ($0 ~ /^<!-- \/parity:[a-z]+ -->$/) { block = ""; next }
    if (block == "" || $0 !~ /^\| `/) next
    line = $0; gsub(/\\\|/, "\001", line)
    n = split(line, c, "|")
    key = trim(c[2]); gsub(/`/, "", key)
    have[block, key] = 1
    cells[block, key] = n - 2
    for (i = 3; i < n; i++) { v = trim(c[i]); gsub("\001", "\\|", v); cell[block, key, i - 2] = v }
    next
}

function plan_for(path,   i) {
    for (i = 1; i <= plans; i++) if (path ~ pre[i]) return i
    return 0
}

function snake(s,   out, i, ch) {
    out = ""
    for (i = 1; i <= length(s); i++) {
        ch = substr(s, i, 1)
        if (ch ~ /[A-Z]/ && i > 1 && substr(s, i - 1, 1) ~ /[a-z0-9]/) out = out "_"
        out = out tolower(ch)
    }
    return out
}

# What will prove a Swift file ported: the unit test named for it and the
# probes that name it, as a first guess.
function proof_for(key,   stem, out, list, n, i, shown, extra) {
    if (key ~ /\/$/) return "probes: the inspector probes, see Probes"
    stem = key; sub(/^.*\//, "", stem); sub(/\.swift$/, "", stem)
    out = ""
    if (stem in testsfor) {
        n = split(testsfor[stem], l, " "); shown = ""
        for (i = 1; i <= n && i <= 3; i++) shown = shown (shown == "" ? "" : ", ") l[i]
        out = "unit: " shown (n > 3 ? " (+" (n - 3) ")" : "")
    }
    list = probesfor[stem]
    if (list != "") {
        n = split(list, l, " "); shown = ""
        for (i = 1; i <= n && i <= 3; i++) { t = l[i]; sub(/^Tests\//, "", t); shown = shown (shown == "" ? "" : ", ") t }
        extra = (n > 3 ? " (+" (n - 3) ")" : "")
        out = out (out == "" ? "" : " · ") "probes: " shown extra
    }
    if (out == "") out = "a probe to write"
    return out
}

function addto(arr, k, v) { if (index(" " arr[k] " ", " " v " ") == 0) arr[k] = arr[k] (arr[k] == "" ? "" : " ") v }

# Which unit tests and probes are about which Swift file, guessed from
# names: a test named for the file or for a longer name starting with it,
# a probe that names the file or whose name holds the file's in snake case.
function link_proofs(   i, j, key, stem, t, sn, pk, pn) {
    for (i = 1; i <= count["swift"]; i++) {
        key = order["swift", i]; stem = key; sub(/^.*\//, "", stem); sub(/\.swift$/, "", stem)
        isstem[stem] = 1
        if (stem in mentions) { pn = split(mentions[stem], pk, " "); for (j = 1; j <= pn; j++) addto(probesfor, stem, pk[j]) }
        sn = snake(stem)
        if (length(sn) < 4) continue
        for (j = 1; j <= count["probes"]; j++) {
            t = order["probes", j]; pk[1] = t; sub(/^.*\//, "", pk[1])
            if (index(pk[1], sn) == 1 || index(pk[1], "_" sn) > 0) addto(probesfor, stem, t)
        }
    }
    for (i = 1; i <= count["tests"]; i++) {
        key = order["tests", i]; t = key; sub(/^.*\//, "", t); sub(/\.swift$/, "", t)
        stem = t; sub(/Tests?$/, "", stem)
        while (stem != "") {
            if (stem in isstem) { addto(testsfor, stem, t); break }
            if (!match(stem, /[A-Z][a-z0-9]*$/) || RSTART == 1) break
            stem = substr(stem, 1, RSTART - 1)
        }
    }
}

function crate_of(goes,   s) { s = goes; sub(/:.*$/, "", s); return trim(s) }

# A test's crate: the Swift file it is named for, or the longest name it
# starts with (TabBarDragTests → TabBar).
function test_goes(key,   stem, i, k) {
    stem = key; sub(/^.*\//, "", stem); sub(/\.swift$/, "", stem); sub(/Tests?$/, "", stem)
    while (stem != "") {
        if (stem in stemgoes) { teststem = stem; return first_crate(stemgoes[stem]) }
        if (!match(stem, /[A-Z][a-z0-9]*$/) || RSTART == 1) break
        stem = substr(stem, 1, RSTART - 1)
    }
    teststem = ""
    i = plan_for(key)
    return (i ? first_crate(crate_of(pgo[i])) : "core")
}

# A test goes to a crate, never a shell: what a view's test checks is the
# model behind the view, and that is core's.
function first_crate(s,   a) {
    split(s, a, " ")
    return (a[1] ~ /^shells/ ? "core" : a[1])
}

function valid_status(s, sec) {
    if (sec == "swift") {
        if (s == "todo" || s == "done") return 1
        if (s ~ /^equivalent: ./) return 1
        if (s ~ /^impossible: ./) return words(s) >= 12 ? 1 : -1
        return 0
    }
    if (sec == "probes") return (s == "todo" || s == "passes" || s ~ /^passes after a platform edit: ./ || s ~ /^not applicable: ./)
    return (s == "todo" || s ~ /^ported: ./ || s ~ /^not applicable: ./)
}
function words(s,   a) { return split(s, a, / +/) }
function kind(s) { sub(/:.*$/, "", s); return s }

function row(sec, key, desc,   i, n, out, v) {
    out = "| `" key "` | " desc
    if (sec == "swift") n = 4; else if (sec == "tests") n = 2; else n = 2
    if ((sec, key) in have) {
        for (i = 1; i <= n; i++) {
            v = ((sec, key, i + 1) in cell) ? cell[sec, key, i + 1] : ""
            if (v == "") v = "todo"
            val[i] = v
        }
        if (cell[sec, key, 1] != desc) warn(key ": its description changed in the Swift source")
    } else {
        if (mode == "check") err(key ": no row in PARITY.md (run port/tools/parity.sh --write)")
        if (sec == "swift") {
            i = plan_for(key)
            val[1] = pgo[i]; val[2] = plin[i]; val[3] = pwin[i]; val[4] = proof_for(key)
        } else if (sec == "tests") {
            val[1] = test_goes(key); val[2] = "todo"
            if (teststem != "" && stemlin[teststem] ~ /^(impossible|equivalent)/ && stemwin[teststem] ~ /^(impossible|equivalent)/)
                val[2] = "not applicable: it tests " teststem ".swift, which has nothing to port on either platform (see its row)"
        }
        else { val[1] = "todo"; val[2] = "todo" }
    }
    for (i = 1; i <= n; i++) out = out " | " val[i]
    # Statuses: Swift rows' Linux and Windows, tests' one, probes' two.
    if (sec == "swift") { check(sec, key, "Linux", val[2]); check(sec, key, "Windows", val[3]); tally("swift", "Linux", val[2]); tally("swift", "Windows", val[3]); if (val[1] == "" || val[4] == "") err(key ": goes-to and proof can't be empty") }
    else if (sec == "tests") { check(sec, key, "status", val[2]); tally("tests", "all", val[2]) }
    else { check(sec, key, "Linux", val[1]); check(sec, key, "Windows", val[2]); tally("probes", "Linux", val[1]); tally("probes", "Windows", val[2]) }
    return out " |"
}

function check(sec, key, what, s,   v) {
    v = valid_status(s, sec)
    if (v == -1) err(key ": " what " says impossible without a sentence of evidence")
    else if (!v) err(key ": " what " status '" s "' isn't one of the words (see the legend)")
}

function tally(sec, plat, s,   k) {
    k = kind(s)
    if (k == "passes after a platform edit") k = "passes"
    tot[sec, plat, k]++
}

function header(sec) {
    if (sec == "swift") return "| Swift file | What it does | Goes to | Linux | Windows | Proof |\n|---|---|---|---|---|---|"
    if (sec == "tests") return "| Swift unit test | What it tests | Rust crate | Status |\n|---|---|---|---|"
    return "| Probe | What it checks | Linux | Windows |\n|---|---|---|---|"
}

function table(sec,   i, key, out) {
    out = header(sec)
    for (i = 1; i <= count[sec]; i++) { key = order[sec, i]; out = out "\n" row(sec, key, inv[sec, key]) }
    return out
}

function cnt(sec, plat, k) { return ((sec, plat, k) in tot) ? tot[sec, plat, k] : 0 }

function totals() {
    return "| | done | equivalent | impossible | todo | rows |\n|---|---|---|---|---|---|\n" \
        "| Linux | " cnt("swift","Linux","done") " | " cnt("swift","Linux","equivalent") " | " cnt("swift","Linux","impossible") " | " cnt("swift","Linux","todo") " | " count["swift"] " |\n" \
        "| Windows | " cnt("swift","Windows","done") " | " cnt("swift","Windows","equivalent") " | " cnt("swift","Windows","impossible") " | " cnt("swift","Windows","todo") " | " count["swift"] " |\n\n" \
        "Probes (" count["probes"] "): Linux " cnt("probes","Linux","passes") " pass, " cnt("probes","Linux","not applicable") " not applicable, " cnt("probes","Linux","todo") " todo; " \
        "Windows " cnt("probes","Windows","passes") " pass, " cnt("probes","Windows","not applicable") " not applicable, " cnt("probes","Windows","todo") " todo.\n" \
        "Unit tests (" count["tests"] "): " cnt("tests","all","ported") " ported, " cnt("tests","all","not applicable") " not applicable, " cnt("tests","all","todo") " todo." \
        (mode == "write" ? "\n\nSwift source: " source "." : "")
}

END {
    # Stems of the Swift rows, for the tests' crates: kept rows first.
    for (i = 1; i <= count["swift"]; i++) {
        key = order["swift", i]; stem = key; sub(/^.*\//, "", stem); sub(/\.swift$/, "", stem)
        if (("swift", key) in have) { stemgoes[stem] = crate_of(cell["swift", key, 2]); stemlin[stem] = cell["swift", key, 3]; stemwin[stem] = cell["swift", key, 4] }
        else { j = plan_for(key); stemgoes[stem] = crate_of(pgo[j]); stemlin[stem] = plin[j]; stemwin[stem] = pwin[j] }
    }
    link_proofs()
    gen["swift"] = table("swift"); gen["tests"] = table("tests"); gen["probes"] = table("probes")
    gen["totals"] = totals()

    # Rows for files the Swift app no longer has.
    for (k in have) {
        split(k, kk, SUBSEP)
        if (kk[1] != "totals" && !((kk[1], kk[2]) in inv)) {
            if (mode == "check") err(kk[2] ": a row for a file the Swift app no longer has")
            else print "parity: dropped the row for " kk[2] ", gone from the Swift app" > "/dev/stderr"
        }
    }

    # The totals as written must be the totals.
    if (mode == "check") {
        intot = 0; written = ""
        for (i = 1; i <= mdlines; i++) {
            if (md[i] == "<!-- parity:totals -->") { intot = 1; continue }
            if (md[i] == "<!-- /parity:totals -->") intot = 0
            else if (intot && md[i] !~ /^Swift source: /) written = written (written == "" ? "" : "\n") md[i]
        }
        sub(/\n+$/, "", written)
        if (mdlines == 0) err("no PARITY.md: run port/tools/parity.sh --write")
        else if (written != gen["totals"]) err("the totals in PARITY.md are out of date (run port/tools/parity.sh --write)")
        if (warnings) print "parity: " warnings " description(s) differ from the Swift source; --write refreshes them" > "/dev/stderr"
        exit errors ? 1 : 0
    }

    # Write: PARITY.md with each block replaced, prose around them kept.
    skip = 0
    for (i = 1; i <= mdlines; i++) {
        if (md[i] ~ /^<!-- parity:[a-z]+ -->$/) {
            b = md[i]; sub(/^<!-- parity:/, "", b); sub(/ -->$/, "", b)
            print md[i]; print gen[b]; skip = 1; continue
        }
        if (md[i] ~ /^<!-- \/parity:[a-z]+ -->$/) skip = 0
        if (!skip) print md[i]
    }
    if (errors) exit 1
}
