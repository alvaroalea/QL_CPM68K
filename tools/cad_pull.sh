#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
#
# cad_pull.sh URL [BRANCH] - brings to extras/cad (a git subtree) what is new in QL_ACad
#
# It is run by every make, so what is not serious (no network, changes without a
# commit...) is only a warning, and the CAD that is here is used. Only a merge
# conflict is an error; the merge is undone.
url=$1
branch=${2:-main}
dir=extras/cad

skip() {
    echo "cad-pull: $1; $dir is not updated" >&2
    exit 0
}

cd "$(dirname "$0")/.." || exit 1
# (a .git here: not the one of another project that has this inside)
[ -e .git ] || skip "this is not a git repository"
GIT_TERMINAL_PROMPT=0 git fetch -q --no-tags "$url" "$branch" || skip "cannot read $url"
new=$(git rev-parse FETCH_HEAD) || exit 1
git merge-base --is-ancestor "$new" HEAD && exit 0      # nothing new
[ "$(git rev-parse "$new^{tree}")" = "$(git rev-parse "HEAD:$dir")" ] && exit 0
[ ! -e "$(git rev-parse --git-path MERGE_HEAD)" ] || skip "there is a merge not finished"
git diff-index --quiet HEAD -- || skip "there are changes without a commit"
git subtree -h >/dev/null 2>&1
[ $? -eq 129 ] || skip "git subtree is not installed"

if ! git subtree merge -P "$dir" -m "Merge QL_ACad $(git rev-parse --short "$new") into $dir" "$new"; then
    if [ -e "$(git rev-parse --git-path MERGE_HEAD)" ]; then
        git merge --abort
    fi
    echo "cad-pull: the merge of $url failed and is undone. To solve it by hand:" >&2
    echo "    git subtree pull -P $dir $url $branch" >&2
    echo "or, to build with the CAD that is here: make CADPULL=0" >&2
    exit 1
fi
