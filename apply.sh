#!/bin/sh
# apply.sh: makes this computer agree with the dotfiles repository.
# The rules are in APPLY.md.

PATH=/usr/bin:/bin:/usr/sbin:/sbin
URL=https://github.com/dlenroc/dotfiles/archive/refs/heads/main.tar.gz

# --- Download ---------------------------------------------------------------
fetch() { # for "curl ... | sh": runs apply.sh from the repository in memory
  _d=$(mktemp -d /dev/shm/dotfiles.XXXXXX 2>/dev/null || mktemp -d)
  trap '_rc=$?; rm -rf "$_d"; exit "$_rc"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  curl --proto =https --proto-redir =https --tlsv1.2 -fsSL -o "$_d/repo.tar.gz" "$URL" ||
    die "the download failed"
  tar -xzf "$_d/repo.tar.gz" -C "$_d" --strip-components 1
  sh "$_d/apply.sh"
}

# --- Small helpers ----------------------------------------------------------
die() { # TEXT: show the error and stop
  printf 'apply.sh: %s\n' "$*" >&2
  exit 1
}

show() { # PATH: the path as the plan shows it (~/ for the home folder)
  case $1 in
    "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

mode_of() { # PATH: the mode, for example 644 (GNU stat, then BSD stat)
  stat -L -c %a "$1" 2>/dev/null || stat -L -f %Lp "$1"
}

owner_of() { # PATH: uid:gid
  stat -c %u:%g "$1" 2>/dev/null || stat -f %u:%g "$1"
}

count() { # FOLDER: the number of items in it, at all levels
  _c=$(find "$1" | wc -l)
  printf '%s' $((_c - 1))
}

infile() { # LINE FILE: true if FILE has LINE
  grep -Fxq -- "$1" "$2"
}

has_control() { # TEXT: true if TEXT has a control character, such as a tab
  case $1 in *["$CONTROL"]*) return 0 ;; esac
  return 1
}

printable() { # TEXT: TEXT with each control character shown as ?
  printf '%s' "$1" | tr '[:cntrl:]' '?'
}

real_dir() { # FOLDER: its path without links
  (cd -P -- "$1" 2>/dev/null && pwd -P)
}

plural() { # NUMBER WORD: "1 change", "2 changes"
  if [ "$1" = 1 ]; then printf '1 %s' "$2"; else printf '%s %ss' "$1" "$2"; fi
}

set_tree() { # TREE: sets DEST (target folder), RUNAS (sudo if needed), OWNER
  case $1 in
    home) DEST=$HOME RUNAS='' OWNER='' ;;
    root) DEST='' RUNAS=$ROOT_SUDO OWNER=0:0 ;; # root paths start with /
  esac
}

# --- Safety: every change must stay inside the target folders ---------------
place_of() { # PATH: its real place: nearest real folder above it, then the rest
  _a=${1%/*} _rest=${1##*/}
  while [ -n "$_a" ] && [ ! -d "$_a" ]; do
    _rest=${_a##*/}/$_rest
    _a=${_a%/*}
  done
  _pa=$(real_dir "${_a:-/}") || return 1
  printf '%s/%s' "${_pa%/}" "$_rest"
}

# The plan step and the do step both call guard: a change in between is found.
guard() { # TREE PATH ACTION: true if PATH may change; else WHY has the reason
  case $1 in home) _pd=$REAL_HOME ;; *) _pd=$REAL_ROOT ;; esac
  WHY="$2 is not a clean absolute path"
  case $2 in /*) ;; *) return 1 ;; esac
  case $2/ in *//* | */./* | */../*) return 1 ;; esac
  WHY="cannot read a folder above $2"
  PLACE=$(place_of "$2") || return 1
  WHY="$2 is outside the target folder of $1 (also through links)"
  case $PLACE in "$_pd"/?*) ;; *) return 1 ;; esac
  [ "$3" = rm ] || return 0
  WHY="$2 is or holds a protected folder (home, repository, work folder)"
  for _x in "$REAL_HOME" "$DOTFILES" "$REAL_WORK"; do
    case $_x/ in "$PLACE"/*) return 1 ;; esac
  done
  WHY="$2 is a top-level folder of /"
  [ "$1" = home ] || case ${PLACE#"$_pd"/} in */*) ;; *) return 1 ;; esac
  return 0
}

# --- Names ------------------------------------------------------------------
# suffixes sets OTHER=1 if a suffix is for another computer.
# $WHERE names the item for errors.
suffixes() { # NAME: sets BASE (NAME without its suffixes) and LVL
  BASE=${1%%##*} LVL=0
  [ -n "$BASE" ] || die "a name has no text before ##: $WHERE"
  _r=${1#"$BASE"}
  while [ -n "$_r" ]; do
    _r=${_r#\#\#}
    _s=${_r%%##*}
    _r=${_r#"$_s"}
    case $_s in
      darwin | linux)
        [ "$LVL" = 2 ] || LVL=1
        [ "$_s" = "$OS" ] || OTHER=1
        ;;
      host.?*)
        LVL=2
        [ "$_s" = "host.$HOST" ] || OTHER=1
        ;;
      *) die "unknown computer suffix ##$_s in $WHERE (use ##darwin, ##linux or ##host.NAME)" ;;
    esac
  done
}

# A word that is not in its place is part of the name.
# KIND is file, dir, link, run or remove.
grammar() { # BASE f|d|l: sets KIND, NAME, CREATE, EXACT, PRIV and EXEC
  _n=$1 CREATE=0 EXACT=0 PRIV=0 EXEC=0
  case $2 in
    f)
      KIND="file"
      case $_n in
        create_?*) _n=${_n#create_} CREATE=1 ;;
        run_?*)
          NAME=${_n#run_} KIND=run
          return 0
          ;;
        remove_?*)
          _n=${_n#remove_} KIND=remove
          dotname
          return 0
          ;;
      esac
      ;;
    d)
      KIND=dir
      case $_n in
        create_?*) _n=${_n#create_} CREATE=1 ;;
        exact_?*) _n=${_n#exact_} EXACT=1 ;;
        remove_?*)
          _n=${_n#remove_} KIND=remove
          dotname
          return 0
          ;;
      esac
      ;;
    l)
      KIND="link"
      dotname
      return 0
      ;;
  esac
  case $_n in private_?*) _n=${_n#private_} PRIV=1 ;; esac
  if [ "$KIND" = file ]; then
    case $_n in executable_?*) _n=${_n#executable_} EXEC=1 ;; esac
  fi
  dotname
}
dotname() { # sets NAME from _n: dot_ becomes .
  case $_n in dot_.*) ;; dot_?*) _n=.${_n#dot_} ;; esac
  NAME=$_n
}

# Line: key level tree kind target private executable create exact source.
# All names are checked, also the names for other computers.
entry() { # TREE LEVEL OTHER REL f|d|l SOURCE: one repository item -> one line
  _rest=$4 _tgt='' _lvl=$2 OTHER=$3
  while :; do
    case $_rest in
      */*) _c=${_rest%%/*} _rest=${_rest#*/} _k=d ;;
      *) _c=$_rest _rest='' _k=$5 ;;
    esac
    suffixes "$_c"
    [ "$LVL" -le "$_lvl" ] || _lvl=$LVL
    grammar "$BASE" "$_k"
    case $NAME in . | ..) die "a name is . or .. after its prefixes: $WHERE" ;; esac
    [ -n "$_rest" ] || break
    _tgt=$_tgt$NAME/
  done
  [ "$OTHER" = 0 ] || return 0
  _key=$1/$_tgt$NAME
  [ "$KIND" != run ] || _key=run:$_key
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$_key" "$_lvl" "$1" "$KIND" "$_tgt$NAME" "$PRIV" "$EXEC" "$CREATE" "$EXACT" "$DOTFILES/$6"
}

# --- Step 1: plan. Reads the computer, changes nothing, uses no sudo. -------
read_repo() { # all items of home/, root/ and their ## variants -> $WORK/items
  : >"$WORK/items"
  set +f
  set -- "$DOTFILES"/home "$DOTFILES"/home##* "$DOTFILES"/root "$DOTFILES"/root##*
  set -f
  for _t; do
    [ -d "$_t" ] && [ ! -L "$_t" ] || continue
    _tn=${_t##*/}
    WHERE=$_tn OTHER=0
    suffixes "$_tn"
    _tb=$BASE _tl=$LVL _to=$OTHER
    _bad=$(find "$_t" -name '.*' -prune -o -name "*[$CONTROL]*" -print | head -n 1)
    [ -z "$_bad" ] ||
      die "a name has a control character (such as a tab): $(printable "${_bad#"$DOTFILES"/}")"
    (cd "$_t" && find . ! -name . \( -name '.*' -prune -o -print \)) | sed 's|^\./||' >"$WORK/paths"
    while IFS= read -r _rel; do
      WHERE=$_tn/$_rel
      if [ -L "$_t/$_rel" ]; then
        _k=l
        ! has_control "$(readlink "$_t/$_rel")" ||
          die "a link text has a control character (such as a tab): $(printable "$WHERE")"
      elif [ -d "$_t/$_rel" ]; then
        _k=d
      elif [ -f "$_t/$_rel" ]; then
        _k=f
      else
        continue
      fi
      entry "$_tb" "$_tl" "$_to" "$_rel" "$_k" "$WHERE" >>"$WORK/items"
    done <"$WORK/paths"
  done
}

# Items inside a folder that lost are dropped.
choose() { # the most specific item per target -> $WORK/winners, $WORK/scripts
  sort -t "$TAB" -k1,1 -k2,2nr "$WORK/items" >"$WORK/sorted"
  : >"$WORK/won"
  _pk='' _pl='' _ps=''
  while IFS="$TAB" read -r _k _l _rest; do
    if [ "$_k" != "$_pk" ]; then
      printf '%s\t%s\n' "$_k" "$_rest" >>"$WORK/won"
    elif [ "$_l" = "$_pl" ]; then
      _s=${_rest##*"$TAB"}
      die "two items have the same target and level: ${_ps#"$DOTFILES"/} and ${_s#"$DOTFILES"/}"
    fi
    _pk=$_k _pl=$_l _ps=${_rest##*"$TAB"}
  done <"$WORK/sorted"
  # private_ and create_ of the used folder apply to all items in it
  : >"$WORK/dirs"
  : >"$WORK/pdirs"
  : >"$WORK/cdirs"
  : >"$WORK/winners"
  : >"$WORK/scripts"
  while IFS="$TAB" read -r _k _t _kind _tg _p _x _c _e _s; do
    case $_tg in
      */*)
        _par=$_t/${_tg%/*}
        infile "$_par" "$WORK/dirs" || continue
        ! infile "$_par" "$WORK/pdirs" || _p=1
        ! infile "$_par" "$WORK/cdirs" || _c=1
        ;;
    esac
    if [ "$_kind" = dir ]; then
      printf '%s\n' "$_t/$_tg" >>"$WORK/dirs"
      [ "$_p" = 0 ] || printf '%s\n' "$_t/$_tg" >>"$WORK/pdirs"
      [ "$_c" = 0 ] || printf '%s\n' "$_t/$_tg" >>"$WORK/cdirs"
    fi
    case $_kind$_p$_x in
      file00) _m=644 ;; file10) _m=600 ;; file01) _m=755 ;; file11) _m=700 ;;
      dir0*) _m=755 ;; dir1*) _m=700 ;;
      *) _m=- ;;
    esac
    if [ "$_kind" = run ]; then
      printf '%s\t%s\t%s\n' "${_tg##*/}" "$_t/$_tg" "$_s" >>"$WORK/scripts"
    else
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_t" "$_kind" "$_tg" "$_m" "$_c" "$_e" "$_s" >>"$WORK/winners"
    fi
  done <"$WORK/won"
}

# read with IFS=TAB joins empty fields, so none is empty: "." means "nothing".
add() { # SYMBOL ACTION TREE PATH ARG...: one line of the plan
  [ "$2" = run ] || {
    guard "$3" "$4" "$2" || die "refused: $WHY"
    printf '%s\t%s\t%s\n' "$PLACE" "$4" "$2" >>"$WORK/places"
  }
  (
    IFS="$TAB"
    printf '%s\n' "$*"
  ) >>"$WORK/plan"
}

away() { # TREE PATH: the plan line that removes what is at PATH
  if [ -d "$2" ] && [ ! -L "$2" ]; then
    add - rm "$1" "$2" "$(count "$2")"
  else
    add - rm "$1" "$2" .
  fi
}

chmod_if() { # TREE PATH MODE: a plan line if the mode is different
  case $(mode_of "$2") in *"$3") ;; *) add '~' chmod "$1" "$2" "$3" ;; esac
}

skipped() { # PATH: true if PATH is in a create_ folder that was not made
  while IFS= read -r _q; do
    case $1 in "$_q"*) return 0 ;; esac
  done <"$WORK/skip"
  return 1
}

plan_item() { # TREE KIND TARGET MODE CREATE EXACT SOURCE
  _p=$DEST/$3
  if [ -e "$_p" ] || [ -L "$_p" ]; then _there=1; else _there=0; fi
  # create_: nothing is written if something is at the target
  case $5$_there$2 in
    11file | 11link) return 0 ;;
    11dir)
      if [ ! -d "$_p" ]; then
        printf '%s/\n' "$_p" >>"$WORK/skip"
        return 0
      fi
      ;;
  esac
  case $2 in
    dir)
      if [ -d "$_p" ]; then
        # A link to a folder is used as the folder, but not a loop.
        if [ -L "$_p" ]; then
          case $(real_dir "${_p%/*}")/ in
            "$(real_dir "$_p")"/*)
              die "refused: $(show "$_p") is a link to its own folder or a folder above it"
              ;;
          esac
        fi
        # A link keeps the mode of its folder.
        [ -L "$_p" ] || [ "$4" != 700 ] || [ "$5" = 1 ] || chmod_if "$1" "$_p" 700
      else
        [ "$_there" = 0 ] || away "$1" "$_p"
        add + mkdir "$1" "$_p" "$4"
      fi
      [ "$6" = 0 ] || printf '%s\t%s\n' "$1" "$_p" >>"$WORK/exact"
      ;;
    file)
      if [ -L "$_p" ]; then
        add '~' put "$1" "$_p" "$4" "$7"
      elif [ "$_there" = 1 ] && [ ! -f "$_p" ]; then
        away "$1" "$_p"
        add + put "$1" "$_p" "$4" "$7"
      elif [ "$_there" = 0 ]; then
        add + put "$1" "$_p" "$4" "$7"
      elif [ ! -r "$_p" ] || ! cmp -s "$7" "$_p"; then
        add '~' put "$1" "$_p" "$4" "$7"
      elif [ "$1" = root ] && [ "$(owner_of "$_p")" != 0:0 ]; then
        add '~' put "$1" "$_p" "$4" "$7"
      else
        chmod_if "$1" "$_p" "$4"
      fi
      ;;
    link)
      _l=$(readlink "$7")
      if [ -L "$_p" ] && [ "$(readlink "$_p")" = "$_l" ]; then return 0; fi
      if [ -d "$_p" ] && [ ! -L "$_p" ]; then
        away "$1" "$_p"
        add + link "$1" "$_p" "$_l"
      elif [ "$_there" = 1 ]; then
        add '~' link "$1" "$_p" "$_l"
      else
        add + link "$1" "$_p" "$_l"
      fi
      ;;
    remove)
      [ "$_there" = 0 ] || away "$1" "$_p"
      ;;
  esac
}

# Stops if a link makes two targets one place, or a removal takes a place that
# another target reaches through a link. Each line of places: PLACE PATH ACTION.
same_place() {
  _a='{ pl[NR] = $1; pa[NR] = $2; ac[NR] = $3 } END {'
  _a=$_a' for (i = 1; i <= NR; i++) for (j = 1; j <= NR; j++)'
  _a=$_a' if (pa[i] != pa[j] && (pl[i] == pl[j] ||'
  _a=$_a' (ac[i] == "rm" && index(pl[j], pl[i] "/") == 1 && index(pa[j], pa[i] "/") != 1)))'
  _a=$_a' { print pa[i] " and " pa[j]; exit } }'
  _m=$(awk -F "$TAB" "$_a" "$WORK/places")
  [ -z "$_m" ] || die "refused: a link makes these one place: $_m"
}

plan() { # -> $WORK/plan
  read_repo
  choose
  : >"$WORK/plan"
  : >"$WORK/places"
  : >"$WORK/exact"
  : >"$WORK/targets"
  : >"$WORK/skip"
  while IFS="$TAB" read -r _t _kind _tg _m _c _e _s; do
    set_tree "$_t"
    printf '%s\n' "$DEST/$_tg" >>"$WORK/targets"
    skipped "$DEST/$_tg" || plan_item "$_t" "$_kind" "$_tg" "$_m" "$_c" "$_e" "$_s"
  done <"$WORK/winners"
  # exact_ folders: remove what no used item names
  while IFS="$TAB" read -r _t _d; do
    [ -d "$_d" ] || continue
    ls -A "$_d" >/dev/null || die "cannot read $_d (an exact_ folder) without sudo"
    set +f
    set -- "$_d"/* "$_d"/.[!.]* "$_d"/..?*
    set -f
    for _e; do
      [ -e "$_e" ] || [ -L "$_e" ] || continue
      ! has_control "$_e" ||
        die "a name has a control character (such as a tab): $(printable "$_e")"
      grep -Fxq $GREP_ICASE -- "$_e" "$WORK/targets" || away "$_t" "$_e"
    done
  done <"$WORK/exact"
  same_place
  sort -t "$TAB" -k1,1 -k2,2 "$WORK/scripts" >"$WORK/scripts.sorted"
  while IFS="$TAB" read -r _n _id _s; do
    _t=${_id%%/*}
    _tg=${_id#*/}
    set_tree "$_t"
    # Skip a script in a create_ folder that was not made.
    ! skipped "$DEST/$_tg" || continue
    case $_tg in */*) _td=${_tg%/*} ;; *) _td=. ;; esac
    add '>' run "$_t" "$_td" "$_s" "${_s#"$DOTFILES"/}"
  done <"$WORK/scripts.sorted"
}

# --- Show the plan and ask --------------------------------------------------
fit() { # TEXT WIDTH: if TEXT is longer than WIDTH, its middle becomes ...
  if [ "${#1}" -le "$2" ]; then
    printf '%s' "$1"
    return 0
  fi
  _h=$((($2 - 3) / 2))
  _head=$(printf '%s' "$1" | cut -c "1-$_h")
  _tail=$(printf '%s' "$1" | cut -c "$((${#1} - $2 + 4 + _h))-")
  printf '%s...%s' "$_head" "$_tail"
}

line() { # SYMBOL TEXT TREE [LINK]: one line, at most 80 columns
  _w=78 _s='' _c='' _o='' _x=''
  if [ "$3" = root ] && [ -n "$SUDO" ]; then _w=71 _s="   ${RED}sudo$OFF"; fi
  case $1 in +) _c=$GREEN ;; '~') _c=$YELLOW ;; -) _c=$RED ;; '>') _c=$CYAN ;; esac
  [ -z "$_c" ] || _o=$OFF
  if [ -n "${4:-}" ]; then
    _x=" -> $(fit "$4" 30)"
    _w=$((_w - ${#_x}))
  fi
  printf '%s%s %s%s%s%s\n' "$_c" "$1" "$(fit "$2" "$_w")" "$_x" "$_o" "$_s"
}

show_plan() { # sets NCHANGES NSCRIPTS
  NSCRIPTS=0
  while IFS="$TAB" read -r _sym _act _tree _path _arg1 _arg2; do
    case $_act in
      rm)
        if [ "$_arg1" != . ]; then
          line - "$(show "$_path")/ ($(plural "$_arg1" item))" "$_tree"
        else
          line - "$(show "$_path")" "$_tree"
        fi
        ;;
      chmod) line '~' "$(show "$_path") $_arg1" "$_tree" ;;
      mkdir) line + "$(show "$_path")/" "$_tree" ;;
      put) line "$_sym" "$(show "$_path")" "$_tree" ;;
      link) line "$_sym" "$(show "$_path")" "$_tree" "$_arg1" ;;
      run)
        line '>' "$_arg2" "$_tree"
        NSCRIPTS=$((NSCRIPTS + 1))
        ;;
    esac
  done <"$WORK/plan"
  NCHANGES=$(($(wc -l <"$WORK/plan") - NSCRIPTS))
}

confirm() { # asks "Apply? [y/N]"; stops unless the answer is y
  _sum=''
  [ "$NCHANGES" = 0 ] || _sum=$(plural "$NCHANGES" change)
  [ "$NSCRIPTS" = 0 ] || _sum="${_sum:+$_sum, }$(plural "$NSCRIPTS" script)"
  if ! (exec </dev/tty) 2>/dev/null; then
    printf '\n%s. No terminal for the question: nothing was changed.\n' "$_sum"
    exit 1
  fi
  printf '\n%s. Apply? [y/N] ' "$_sum"
  read -r _ans </dev/tty || {
    _ans=''
    echo
  }
  case $_ans in
    y | Y | yes) ;;
    *)
      printf 'Nothing was changed.\n'
      exit 0
      ;;
  esac
}

# --- Step 2: do the plan. A failed step shows "!"; the rest goes on ---------
put() { # SRC DST MODE: a temporary file in the target folder, then a rename
  [ ! -d "$2" ] || return 1
  _tmp=$($RUNAS mktemp "${2%/*}/.dotfiles.XXXXXX") || return 1
  if $RUNAS chmod "$3" "$_tmp" && { [ -z "$OWNER" ] || $RUNAS chown "$OWNER" "$_tmp"; } &&
    $RUNAS cp -- "$1" "$_tmp" && $RUNAS mv -f -- "$_tmp" "$2"; then
    return 0
  fi
  $RUNAS rm -f -- "$_tmp"
  return 1
}

as_planned() { # PATH COUNT: true if PATH is as planned (. = not a folder)
  if [ -d "$1" ] && [ ! -L "$1" ]; then [ "$(count "$1")" = "$2" ]; else [ "$2" = . ]; fi
}

act() { # TREE ACTION PATH ARG1 ARG2
  guard "$1" "$3" "$2" || {
    printf 'apply.sh: refused: %s\n' "$WHY" >&2
    return 1
  }
  case $2 in
    rm) as_planned "$3" "$4" && $RUNAS rm -rf -- "$3" ;;
    mkdir)
      $RUNAS mkdir -- "$3" && $RUNAS chmod "$4" "$3" &&
        { [ -z "$OWNER" ] || $RUNAS chown "$OWNER" "$3"; }
      ;;
    chmod) [ ! -L "$3" ] && $RUNAS chmod "$4" "$3" ;;
    put) { [ ! -L "$3" ] || $RUNAS rm -f -- "$3"; } && put "$5" "$3" "$4" ;;
    link)
      $RUNAS rm -f -- "$3" && $RUNAS ln -s -- "$4" "$3" &&
        { [ -z "$OWNER" ] || $RUNAS chown -h "$OWNER" "$3"; }
      ;;
  esac
}

script() { # FOLDER SOURCE LABEL: runs a run_ script in FOLDER of this tree
  printf '> %s\n' "$3"
  _dir=$DEST/$1
  [ "$1" != . ] || _dir=$DEST
  $RUNAS env DOTFILES="$DOTFILES" OS="$OS" HOST="$HOST" CHANGED="$WORK/changed" \
    APPLY_USER="$APPLY_USER" APPLY_HOME="$HOME" \
    sh -c 'cd -- "$1" && exec sh "$2"' script "${_dir:-/}" "$2" </dev/tty || {
    printf '%s! %s%s\n' "$RED" "$3" "$OFF"
    STATUS=1
  }
}

do_plan() { # each line of $WORK/plan, in order
  : >"$WORK/changed"
  _last=''
  while IFS="$TAB" read -r _sym _act _tree _path _arg1 _arg2; do
    set_tree "$_tree"
    if [ "$_act" = run ]; then
      umask 022
      script "$_path" "$_arg1" "$_arg2"
      continue
    fi
    if ! act "$_tree" "$_act" "$_path" "$_arg1" "$_arg2"; then
      printf '%s! %s%s\n' "$RED" "$(show "$_path")" "$OFF"
      STATUS=1
      continue
    fi
    [ "$_path" = "$_last" ] || printf '%s\n' "$_path" >>"$WORK/changed"
    _last=$_path
  done <"$WORK/plan"
}

# --- Start ------------------------------------------------------------------
main() {
  set -eu
  [ $# -eq 0 ] || die "options are not allowed"
  case $0 in
    apply.sh | */apply.sh) ;;
    *)
      fetch
      return 0
      ;;
  esac
  IFS='
'
  LC_ALL=C
  export PATH LC_ALL
  set -f
  umask 077
  case $(uname -s) in
    Darwin) OS=darwin GREP_ICASE=-i ;;
    Linux) OS=linux GREP_ICASE='' ;;
    *) die "this computer does not use macOS or Linux" ;;
  esac
  HOST=$({ [ "$OS" = darwin ] && scutil --get LocalHostName 2>/dev/null; } ||
    hostname -s 2>/dev/null || uname -n)
  HOST=${HOST%%.*}
  TAB=$(printf '\t')
  # Control characters are refused in names: they can disguise the plan.
  CONTROL=$(printf '\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017')
  CONTROL=$CONTROL$(printf '\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177')
  HOME=${HOME%/}
  [ -n "$HOME" ] || die "HOME is not a folder below /"
  DOTFILES=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
  ! has_control "$HOME$DOTFILES" ||
    die "the home folder or the repository folder has a control character (such as a tab) in its path"
  REAL_HOME=$(real_dir "$HOME") || die "the home folder $HOME does not exist"
  REAL_ROOT='' # the real path of /, without the last /
  APPLY_USER=$(id -un)
  if [ "$(id -u)" = 0 ]; then SUDO=''; else SUDO=sudo; fi
  STATUS=0 ROOT_SUDO=''
  RED='' GREEN='' YELLOW='' CYAN='' OFF=''
  if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    RED=$(printf '\033[31m') GREEN=$(printf '\033[32m') YELLOW=$(printf '\033[33m')
    CYAN=$(printf '\033[36m') OFF=$(printf '\033[0m')
  fi
  WORK=$(mktemp -d)
  REAL_WORK=$(real_dir "$WORK")
  trap '_rc=$?; rm -rf "$WORK"; [ -z "$ROOT_SUDO" ] || sudo -k; exit "$_rc"' EXIT
  # Ctrl-C stops at once
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP

  plan
  show_plan
  if [ ! -s "$WORK/plan" ]; then
    printf 'Nothing to do.\n'
    return 0
  fi
  confirm
  if [ -n "$SUDO" ] && cut -f3 "$WORK/plan" | grep -qx root; then
    $SUDO -v || die "sudo failed. Nothing was changed."
    ROOT_SUDO=$SUDO
  fi
  do_plan
  [ "$STATUS" = 0 ] || {
    printf 'Some steps failed: see the lines with !.\n'
    exit 1
  }
  printf 'Done.\n'
}

main "$@"
