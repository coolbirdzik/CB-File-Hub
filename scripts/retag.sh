#!/bin/bash
# Recreate annotated tag on HEAD and force-push to trigger CI rebuild
# Usage: bash scripts/retag.sh                  (pick one of the latest tags)
#        bash scripts/retag.sh v1.2.3           (that tag, pick the remote)
#        bash scripts/retag.sh v1.2.3 origin    (no questions)
#        RETAG_COUNT=20 bash scripts/retag.sh   (longer list, default 10)
#
# When run interactively (TTY), lists the latest tags and the git remotes and
# lets you pick. Non-interactive: takes the latest tag reachable from HEAD and
# prefers 'origin', falling back to the first remote.

set -e

TAG="$1"
REMOTE="$2"
INTERACTIVE=0
if [ -t 0 ] && [ -t 1 ]; then INTERACTIVE=1; fi

# The version a release built from HEAD would have.
HEAD_TAG="v$(git show HEAD:cb_file_manager/pubspec.yaml | tr -d '\r' | sed -n 's/^version: *\([^+ ]*\).*/\1/p')"

if [ -z "$TAG" ] && [ "$INTERACTIVE" -eq 1 ]; then
    mapfile -t TAGS < <(git for-each-ref --sort=-v:refname --count="${RETAG_COUNT:-10}" --format='%(refname:short)' 'refs/tags/v*')
    if [ "${#TAGS[@]}" -eq 0 ]; then
        echo "Error: no tags found"
        exit 1
    fi
    echo "Latest tags:"
    for i in "${!TAGS[@]}"; do
        NOTE=""
        if [ "${TAGS[$i]}" = "$HEAD_TAG" ]; then NOTE="  <- current version"; fi
        printf '  %2d) %-10s %s%s\n' "$((i+1))" "${TAGS[$i]}" "$(git log -1 --format='%cs  %h' "${TAGS[$i]}")" "$NOTE"
    done
    while [ -z "$TAG" ]; do
        printf "Choose tag [default: %s]: " "${TAGS[0]}"
        read -r CHOICE
        if [ -z "$CHOICE" ]; then
            TAG="${TAGS[0]}"
        elif [[ "$CHOICE" =~ ^[0-9]+$ ]] && (( 10#$CHOICE >= 1 && 10#$CHOICE <= ${#TAGS[@]} )); then
            TAG="${TAGS[$((10#$CHOICE-1))]}"
        elif git rev-parse -q --verify "refs/tags/$CHOICE" > /dev/null; then
            TAG="$CHOICE"
        else
            echo "No such tag: $CHOICE"
        fi
    done
elif [ -z "$TAG" ]; then
    echo "Detecting latest tag..."
    TAG=$(git describe --tags --abbrev=0 HEAD 2>/dev/null) || true
    if [ -z "$TAG" ]; then
        echo "Error: no tags found"
        exit 1
    fi
fi

# The tag moves to HEAD, and the release workflow rejects a tag that differs
# from the version in pubspec.yaml.
if [ "$TAG" != "$HEAD_TAG" ]; then
    echo ""
    echo "Warning: HEAD is $HEAD_TAG. $TAG would move to HEAD and its release build would fail."
    if [ "$INTERACTIVE" -eq 1 ]; then
        printf "Move %s anyway? [y/N]: " "$TAG"
        read -r CHOICE
        if [[ ! "$CHOICE" =~ ^[Yy]$ ]]; then
            echo "Cancelled, nothing changed."
            exit 1
        fi
    fi
fi

# Collect remotes
mapfile -t REMOTES < <(git remote)
if [ "${#REMOTES[@]}" -eq 0 ]; then
    echo "Error: no git remote configured"
    exit 1
fi

# Pick remote
if [ -n "$REMOTE" ]; then
    if ! printf '%s\n' "${REMOTES[@]}" | grep -qxF -- "$REMOTE"; then
        echo "Error: remote '$REMOTE' not found"
        exit 1
    fi
elif [ "$INTERACTIVE" -eq 1 ]; then
    echo ""
    echo "Available remotes:"
    for i in "${!REMOTES[@]}"; do
        echo "  $((i+1))) ${REMOTES[$i]}"
    done
    DEFAULT="origin"
    if ! printf '%s\n' "${REMOTES[@]}" | grep -qx "origin"; then
        DEFAULT="${REMOTES[0]}"
    fi
    printf "Choose remote [default: %s]: " "$DEFAULT"
    read -r CHOICE
    if [[ "$CHOICE" =~ ^[0-9]+$ ]] && (( CHOICE >= 1 && CHOICE <= ${#REMOTES[@]} )); then
        REMOTE="${REMOTES[$((CHOICE-1))]}"
    elif [ -n "$CHOICE" ]; then
        if printf '%s\n' "${REMOTES[@]}" | grep -qx "$CHOICE"; then
            REMOTE="$CHOICE"
        else
            echo "Error: remote '$CHOICE' not found"
            exit 1
        fi
    else
        REMOTE="$DEFAULT"
    fi
else
    REMOTE=$(printf '%s\n' "${REMOTES[@]}" | grep -m1 '^origin$' || printf '%s\n' "${REMOTES[@]}" | head -1)
fi

echo ""
echo "Tag:    $TAG"
echo "Commit: $(git log -1 --format='%h %s' HEAD)"
echo "Remote: $REMOTE"
echo "Recreating annotated tag..."
git tag -f -a "$TAG" -m "Rebuild $TAG - auto-incremented build number"

echo "Force-pushing tag to $REMOTE..."
git push "$REMOTE" "$TAG" -f
echo "Done. CI will auto-increment build_number on each build."
