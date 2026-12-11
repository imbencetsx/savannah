# What each file says it does, one line per file: "path<TAB>words".
#
# A Swift file opens with a comment saying what it is for (Search's rule);
# that comment, after the imports, is the description. A probe's is its
# docstring. A file without one gets its first doc comment and the type it
# is on, and says so, rather than a guess. Plain POSIX awk: it runs as
# macOS's awk, Git Bash's gawk and Ubuntu's mawk.

function flush(   text) {
    if (file == "") return
    if (opening != "") text = opening
    else if (doc != "") text = "No opening comment; on `" decl "`: " doc
    else if (decl != "") text = "No opening comment; declares `" decl "`."
    else text = "No opening comment."
    print file "\t" clamp(tidy(text))
}

function tidy(s) {
    gsub(/\t/, " ", s)
    sub(/^\[savannah\] /, "", s)
    gsub(/  +/, " ", s)
    sub(/^ /, "", s); sub(/ $/, "", s)
    gsub(/\|/, "\\|", s)
    return s
}

# As many whole sentences as fit in about two hundred characters, or the
# first one cut at a word when it alone is longer.
function clamp(s,   i, c, best) {
    if (length(s) <= 220) return s
    best = 0
    for (i = 30; i <= 220; i++) {
        c = substr(s, i, 2)
        if (c == ". " || c == "? " || c == "! ") best = i
    }
    if (best > 0) return substr(s, 1, best)
    s = substr(s, 1, 200)
    sub(/ [^ ]*$/, "", s)
    return s "…"
}

function add(line) {
    if (line == "") { if (buf != "") buf = buf " "; return }
    buf = buf (buf == "" || buf ~ / $/ ? "" : " ") line
}

FNR == 1 {
    flush()
    file = FILENAME; opening = ""; doc = ""; decl = ""; buf = ""
    state = 0; py = (FILENAME ~ /\.py$/)
}

# A probe: its docstring, first paragraph or two.
py && state == 0 {
    if ($0 ~ /^#/ || $0 ~ /^[ \t]*$/) next
    if ($0 ~ /^[rRuU]?("""|''')/) {
        line = $0; sub(/^[rRuU]?("""|''')/, "", line)
        if (line ~ /("""|''')/) { sub(/("""|''').*$/, "", line); add(line); opening = buf; state = 2; next }
        add(line); state = 1; next
    }
    state = 2; next
}
py && state == 1 {
    line = $0
    if (line ~ /("""|''')/) { sub(/("""|''').*$/, "", line); add(line); opening = buf; state = 2; next }
    gsub(/^[ \t]+/, "", line); add(line); next
}
py { next }

# A Swift file: the comment after the imports.
state == 0 && /^[ \t]*$/ { next }
state == 0 && /^(@preconcurrency |@_exported |@testable )?import / { next }
state == 0 && /^#(if|else|elseif|endif)/ { next }
state == 0 && /^[ \t]*\/\// { state = 1 }
state == 0 { state = 2 }
state == 1 && /^[ \t]*\/\// {
    line = $0; sub(/^[ \t]*\/\/\/?[ \t]?/, "", line); add(line); next
}
state == 1 { opening = buf; buf = ""; state = 2 }

# No opening comment: the first type declared and the first doc comment.
state == 2 && decl == "" && match($0, /(class|struct|enum|extension|protocol|actor) [A-Za-z_][A-Za-z0-9_.]*/) {
    d = substr($0, RSTART, RLENGTH); sub(/^[a-z]+ /, "", d); decl = d
}
state == 2 && opening == "" && doc == "" && /^[ \t]*\/\/\// {
    line = $0; sub(/^[ \t]*\/\/\/[ \t]?/, "", line); add(line); indoc = 1; next
}
state == 2 && indoc { doc = buf; indoc = 0 }

END {
    if (state == 1) opening = buf
    if (indoc) doc = buf
    flush()
}
