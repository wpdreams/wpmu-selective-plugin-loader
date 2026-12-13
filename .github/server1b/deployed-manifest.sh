#!/usr/bin/env bash
# deployed-manifest.sh <upload dir> <commit sha> <artifact dir>
#
# The one writer of the two files every deploy workflow ships to server1b (README "Deploy routes"). Each workflow carries a
# byte-identical copy as .github/server1b/deployed-manifest.sh and runs it on the folder it is about to upload:
#   <upload dir>/.deployed-commit    the sha and a newline;
#   <upload dir>/.deployed-manifest  "<sha256>  ./<path>" per regular file of the upload dir, .deployed-commit included and
#                                    itself left out, sorted by path bytes: byte for byte what files/sbin/tree-hash prints
#                                    for that folder on the box, minus its ./.deployed-manifest line (verify compares them);
# then copies both into <artifact dir> (made if missing, its parent never) as deployed-commit and deployed-manifest:
# actions/upload-artifact skips hidden files. Prints one line on stdout, "deployed-manifest: <n> files, commit <sha>", and
# never a file's content.
#
# Exit 2 (one ERROR line): a bad usage: not three arguments, a sha that is not 40 lowercase hex, an upload dir that is not a
# folder (a symlink is refused, trailing slashes or not), an artifact dir that exists and is not an empty folder (or is a
# symlink), one whose parent is not a folder, or one inside the upload dir. Every other failure exits exactly 1.
# Exit 1 (nothing written): the upload dir holds what verify could not prove (one ERROR line per entry, at most 20 named,
# then the count): a symlink, anything neither a regular file nor a folder, a name with a control character (C0, DEL, or a
# UTF-8 C1) or a backslash, a folder deeper than tree-hash walks (255 levels below the top), ./.updater-manifest (tree-hash
# leaves it out) or a ./.deployed-commit or ./.deployed-manifest that is a folder. Also exit 1: no file at all (a manifest
# of .deployed-commit alone proves nothing), or a step that failed, after which the files written so far are removed.
# A stale .deployed-commit or .deployed-manifest at the top is replaced (removed first, so a file hard-linked to it keeps its
# content), never listed. Needs bash 5, coreutils and GNU findutils only.
set -euo pipefail
shopt -s lastpipe
export LC_ALL=C
unset CDPATH POSIXLY_CORRECT
umask 022

ME=deployed-manifest
MAX_NAMED=20
# tree-hash stops at 256 open folders, the top counted: a folder 256 levels below the top cannot be walked
MAX_DIR_DEPTH=255

said=0  # 1 once an ERROR line explains the exit
final=1 # the exit status of any failure: 2 only from usage_error, 1 for everything else (a command's own status never leaks)
wrote=0 # 1 from the first write on: a failure then removes the files
up='' art='' art_made=0
on_exit() {
  local rc=$?
  [ "$rc" -ne 0 ] || return 0
  if [ "$wrote" -eq 1 ]; then
    rm -f -- "${up:?}/.deployed-commit" "${up:?}/.deployed-manifest" "${art:?}/deployed-commit" "${art:?}/deployed-manifest"
    if [ "$art_made" -eq 1 ]; then rmdir -- "${art:?}" 2>/dev/null || true; fi
  fi
  if [ "$said" -eq 0 ] && [ "$wrote" -eq 1 ]; then
    printf 'ERROR %s: a step failed (status %d); the files written are removed\n' "$ME" "$rc" >&2 || true
  elif [ "$said" -eq 0 ]; then
    printf 'ERROR %s: a step failed (status %d)\n' "$ME" "$rc" >&2 || true
  fi
  exit "$final"
}
trap on_exit EXIT
trap 'exit 1' HUP INT TERM

# die <status> <message>: one ERROR line, then the exit
die() {
  said=1
  final=$1
  printf 'ERROR %s: %s\n' "$ME" "$2" >&2
  exit "$1"
}
usage_error() { die 2 "$1 (usage: deployed-manifest.sh <upload dir> <commit sha> <artifact dir>)"; }

[ "$#" -eq 3 ] || usage_error "3 arguments needed, $# given"
# a relative path gets a leading ./, so a folder named -delete or - is a path to find and cd, never an option or OLDPWD
up_arg=$1 sha=$2 art_arg=$3
case "$up_arg" in '' | /*) ;; *) up_arg=./$up_arg ;; esac
case "$art_arg" in '' | /*) ;; *) art_arg=./$art_arg ;; esac
# trailing slashes go ([ -L "link/" ] is false: the slash follows the link), "/" stays "/"
while [ "${#up_arg}" -gt 1 ] && [ "${up_arg%/}" != "$up_arg" ]; do up_arg=${up_arg%/}; done
while [ "${#art_arg}" -gt 1 ] && [ "${art_arg%/}" != "$art_arg" ]; do art_arg=${art_arg%/}; done
[[ $sha =~ ^[0-9a-f]{40}$ ]] || usage_error "<commit sha> must be exactly 40 lowercase hex characters"
[ -n "$up_arg" ] && [ -d "$up_arg" ] && [ ! -L "$up_arg" ] ||
  usage_error "<upload dir> must be an existing folder, not a symlink"
[ -n "$art_arg" ] || usage_error "<artifact dir> is empty"
up=$(cd -- "$up_arg" && pwd -P) || usage_error "<upload dir> cannot be entered"
art=$(realpath -m -- "$art_arg") || usage_error "<artifact dir> cannot be resolved"
case "$art/" in
  "$up"/*) usage_error "<artifact dir> is inside <upload dir>: its files would be listed and shipped" ;;
esac
art_made=1
if [ -e "$art_arg" ] || [ -L "$art_arg" ]; then
  [ -d "$art_arg" ] && [ ! -L "$art_arg" ] || usage_error "<artifact dir> exists and is not a folder (a symlink is refused)"
  [ -z "$(find "$art" -mindepth 1 -maxdepth 1 -print -quit)" ] || usage_error "<artifact dir> exists and is not empty"
  art_made=0
else
  # only the artifact dir itself is made, so a failure leaves no folder of the writer's behind
  art_parent=${art%/*}
  [ -d "${art_parent:-/}" ] ||
    usage_error "<artifact dir>'s parent folder does not exist: only the artifact dir itself is made"
fi

# --- the check: every entry must be one verify can prove; nothing is written before it passes ---
bad=0
files=0
# one record per entry, "<path>\t<type>\t<depth>", sorted by path; type and depth are read from the end, so a tab in a name
# cannot shift them
find "$up" -mindepth 1 -printf '%P\t%y\t%d\0' | sort -z | while IFS= read -r -d '' rec; do
  depth=${rec##*$'\t'}
  rest=${rec%$'\t'*}
  type=${rest##*$'\t'}
  rel=${rest%$'\t'*}
  base=${rel##*/}
  why=()
  case "$type" in
    l) why+=("a symlink") ;;
    f | d) ;;
    *) why+=("not a regular file or a folder (find type $type)") ;;
  esac
  if [[ $base == *[[:cntrl:]]* || $base == *$'\xc2'[$'\x80'-$'\x9f']* ]]; then why+=("a control character in its name"); fi
  if [[ $base == *\\* ]]; then why+=("a backslash in its name"); fi
  if [ "$type" = d ] && [ "$depth" -eq $((MAX_DIR_DEPTH + 1)) ]; then
    why+=("a folder deeper than tree-hash walks ($MAX_DIR_DEPTH levels below the top)")
  fi
  if [ "$depth" -eq 1 ]; then
    case "$rel" in
      .updater-manifest) why+=("tree-hash leaves this name at the top out, so verify would never prove it") ;;
      .deployed-commit | .deployed-manifest)
        if [ "$type" = d ]; then why+=("the writer's own name, a folder it cannot replace"); fi
        ;;
    esac
  fi
  if [ "${#why[@]}" -gt 0 ]; then
    bad=$((bad + 1))
    if [ "$bad" -le "$MAX_NAMED" ]; then
      msg=${why[0]}
      for w in "${why[@]:1}"; do msg+="; $w"; done
      printf 'ERROR %s: %s: %s\n' "$ME" "$(printf '%q' "./$rel")" "$msg" >&2
    fi
    continue
  fi
  if [ "$type" = f ]; then
    case "$rel" in
      .deployed-commit | .deployed-manifest) ;;
      *) files=$((files + 1)) ;;
    esac
  fi
done
if [ "$bad" -gt 0 ]; then
  die 1 "$bad entries verify could not prove ($((bad < MAX_NAMED ? bad : MAX_NAMED)) named); nothing written"
fi
if [ "$files" -eq 0 ]; then
  die 1 "$(printf '%q' "$up") holds no file: a manifest of .deployed-commit alone proves nothing; nothing written"
fi

# --- the write: .deployed-commit, then .deployed-manifest, then the artifact copies ---
wrote=1
rm -f -- "${up:?}/.deployed-commit" "${up:?}/.deployed-manifest"
printf '%s\n' "$sha" >"$up/.deployed-commit"
# every regular file but the manifest, as "./<path>", sorted by path bytes (tree-hash's order), .deployed-commit included
names=()
(
  cd -- "$up"
  find . -type f ! -path ./.deployed-manifest -print0
) | sort -z | mapfile -d '' -t names
n=${#names[@]}
[ "$n" -eq $((files + 1)) ] ||
  die 1 "the upload dir changed while it was read ($((files + 1)) files checked, $n listed); the files written are removed"
# Only the digests are taken from sha256sum, one line per name in the order given; the names are printed from find's own
# list, since uutils' sha256sum (Ubuntu 26.04) prints a byte that is not UTF-8 as U+FFFD. A name of printable ASCII must
# come back as given, which proves the pairing.
sums=()
(
  cd -- "$up"
  printf '%s\0' "${names[@]}" | xargs -0 -r sha256sum --
) | mapfile -t sums
[ "${#sums[@]}" -eq "$n" ] || die 1 "sha256sum printed ${#sums[@]} lines for $n files; the files written are removed"
for i in "${!names[@]}"; do
  [[ ${sums[i]} =~ ^[0-9a-f]{64}\ \ \./. ]] ||
    die 1 "sha256sum printed a line that is not \"<sha256>  ./<path>\"; the files written are removed"
  if [[ ${names[i]} != *[![:print:]]* ]] && [ "${sums[i]:66}" != "${names[i]}" ]; then
    die 1 "sha256sum's lines are not in the order of the names given; the files written are removed"
  fi
  printf '%s  %s\n' "${sums[i]:0:64}" "${names[i]}"
done >"$up/.deployed-manifest"

if [ "$art_made" -eq 1 ]; then mkdir -- "$art"; fi
cp -- "$up/.deployed-commit" "$art/deployed-commit"
cp -- "$up/.deployed-manifest" "$art/deployed-manifest"
wrote=0
printf '%s: %d files, commit %s\n' "$ME" "$n" "$sha"
