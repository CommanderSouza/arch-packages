#!/usr/bin/env fish
# Publishes the newest package of each given project on GitHub:
#   1. a release of the project's own repo, tagged <pkgname>-<pkgver>-<pkgrel>, with the
#      package and its signature;
#   2. the pacman repository: the release `x86_64` of CommanderSouza/arch-packages holds every
#      package, its signature and the signed `souzaricardo` database.
#
#   fish publish.fish ~/Projects/lucarne [~/Projects/carnet ...]
#
# Each project must be pushed to GitHub first: a published binary needs its source public.
# The packages are signed with Ricardo's OpenPGP key; gpg may ask for its passphrase.

set -g owner CommanderSouza
set -g key F20297DD4D26F64FF96FF52C5E9BDA837BCE7753
set -g db souzaricardo
set -g store $HOME/.local/state/arch-packages/x86_64
set -g api https://api.github.com/repos/$owner
set -g uploads https://uploads.github.com/repos/$owner

function gh_curl
    curl -sf -H "Authorization: token "(cat ~/.secrets/github.token) -H 'Accept: application/vnd.github+json' $argv
end

# Prints the id of the release tagged $argv[2] in repo $argv[1], creating it at commit $argv[3].
function release_id -a repo tag commit body
    set -l id (gh_curl $api/$repo/releases/tags/$tag | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["id"])' 2>/dev/null)
    if test -z "$id"
        set -l json (python3 -I -c 'import json,sys; t,c,b=sys.argv[1:4]; print(json.dumps({"tag_name":t,"target_commitish":c,"name":t,"body":b}))' $tag $commit $body)
        set id (gh_curl -X POST -H 'Content-Type: application/json' -d $json $api/$repo/releases | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["id"])')
    end
    echo $id
end

# Prints "name id" for each asset of release $argv[2] in repo $argv[1].
function assets -a repo id
    gh_curl "$api/$repo/releases/$id/assets?per_page=100" | python3 -I -c 'import json,sys
for a in json.load(sys.stdin): print(a["name"], a["id"])'
end

# Uploads file $argv[3] as asset $argv[4] (default: its own name), replacing one of that name.
function upload -a repo id file name
    test -n "$name"; or set name (path basename $file)
    for line in (assets $repo $id)
        set -l a (string split ' ' $line)
        if test "$a[1]" = $name
            gh_curl -X DELETE $api/$repo/releases/assets/$a[2] >/dev/null; or return 1
        end
    end
    gh_curl -X POST -H 'Content-Type: application/octet-stream' --data-binary @$file \
        "$uploads/$repo/releases/$id/assets?name=$name" >/dev/null
end

function publish -a project
    set -l project (path resolve $project)
    set -l repo (path basename $project)
    set -l pkg (path filter -f $project/dist/*.pkg.tar.zst)
    if test (count $pkg) -ne 1
        echo "$repo: expected one package in dist/, found "(count $pkg) >&2
        return 1
    end
    set -l info (bsdtar -xOf $pkg .PKGINFO)
    set -l name (string replace -rf '^pkgname = ' '' $info)
    set -l version (string replace -rf '^pkgver = ' '' $info)
    set -l tag $name-$version
    set -l file (path basename $pkg)

    # The source must be on GitHub already.
    set -l branch (git -C $project rev-parse --abbrev-ref HEAD)
    set -l commit (git -C $project rev-parse HEAD)
    set -l remote (gh_curl $api/$repo/commits/$branch | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["sha"])')
    if test "$remote" != $commit
        echo "$repo: $branch is not pushed to GitHub ($commit, GitHub has $remote)" >&2
        return 1
    end

    mkdir -p $store
    if not test -f $store/$file.sig; or not cmp -s $pkg $store/$file
        cp $pkg $store/$file; or return 1
        gpg --batch --yes --detach-sign --no-armor -u $key -o $store/$file.sig $store/$file; or return 1
    end

    # 1. The project's own release.
    set -l id (release_id $repo $tag $commit "Arch Linux package. Install it from the pacman repository (https://github.com/$owner/arch-packages), or with `sudo pacman -U $file`.")
    test -n "$id"; or return 1
    set -l have (assets $repo $id | string replace -r ' .*' '')
    for f in $store/$file $store/$file.sig
        contains (path basename $f) $have; or upload $repo $id $f; or return 1
    end

    # 2. The pacman repository: add the package (dropping its older version), then upload.
    set -l old (path filter -f $store/$name-*.pkg.tar.zst | string match -v $store/$file)
    repo-add -q -s -k $key -R $store/$db.db.tar.gz $store/$file; or return 1
    set -l rid (release_id arch-packages x86_64 main "The pacman repository. See the README for the setup.")
    test -n "$rid"; or return 1
    set have (assets arch-packages $rid | string replace -r ' .*' '')
    for f in $store/$file $store/$file.sig
        contains (path basename $f) $have; or upload arch-packages $rid $f; or return 1
    end
    for ext in db db.sig files files.sig
        set -l source (string replace -r '^(db|files)' '$1.tar.gz' $ext)
        upload arch-packages $rid $store/$db.$source $db.$ext; or return 1
    end
    # The older versions repo-add removed go from the release too.
    for line in (assets arch-packages $rid)
        set -l a (string split ' ' $line)
        if string match -q -r "^"(string escape --style=regex $name)'-[^-]+-[^-]+-[^-]+\.pkg\.tar\.zst(\.sig)?$' $a[1]
            and not string match -q "$file*" $a[1]
            and not test -e $store/$a[1]
            gh_curl -X DELETE $api/arch-packages/releases/assets/$a[2] >/dev/null
        end
    end
    for f in $old $old.sig
        test -e $f; and rm $f
    end
    echo "$repo: published $tag"
end

for project in $argv
    publish $project; or exit 1
end
