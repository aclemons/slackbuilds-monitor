#!/bin/bash

# Copyright (C) 2016-2022 Andrew Clemons, Wellington New Zealand
# Copyright (C) 2022-2025 Andrew Clemons, Tokyo Japan
#
# Permission is hereby granted, free of charge, to any person obtaining a copy of
# this software and associated documentation files (the "Software"), to deal in
# the Software without restriction, including without limitation the rights to
# use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
# the Software, and to permit persons to whom the Software is furnished to do so,
# subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
# FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
# COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
# IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
# CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

set -e
set -o pipefail

curl_fetch() {
  curl -f -s -S --connect-timeout 10 --max-time 60 --retry 2 --retry-max-time 180 "$@"
}

w3m_fetch() {
  w3m -T text/html  -o frame=0 -o meta_refresh=0 -o auto_image=0 -dump "$1"
}

for cmd in w3m git curl jq xmllint ; do
  if ! command -v "$cmd" > /dev/null 2>&1 ; then
    >&2 printf "This script requires %s to run.\n" "$cmd"
    exit 1
  fi
done

GITHUB_TOKEN="${GITHUB_TOKEN:-$(pass github | head -1)}"

SLACKBUILDS_DIR=${SLACKBUILDS_DIR:-~/workspace/slackbuilds.org}
MYSLACKBUILDS_DIR=${MYSLACKBUILDS_DIR:-~/workspace/slackbuilds}
HINTS_DIR=${HINTS_DIR:-~/workspace/slackrepo-local-hints}
MAINTAINER=${MAINTAINER:-andrew clemons}
WITH_HASKELL=${WITH_HASKELL:-no}

if [[ -z $MAINTAINER ]] ; then
 >&2 printf "maintainer?\n"
 exit 1
fi

{
    find "$MYSLACKBUILDS_DIR" -maxdepth 3 -name \*.info -print0
    find "$HINTS_DIR" -maxdepth 3 -name \*.hint -print0
    find "$SLACKBUILDS_DIR" -maxdepth 3 -name \*.info -print0 |
      while IFS= read -r -d '' info ; do
        if grep -Fi -- "$MAINTAINER" "$info" > /dev/null ; then
          printf '%s\0' "$info"
        else
          status=$?
          if [[ $status != 1 ]] ; then
            exit "$status"
          fi
        fi
      done
} | while IFS= read -r -d '' project ; do

  VERSION=
  PRGNAM=
  # shellcheck source=/dev/null
  . "$project"

  FILENAME="$(basename "$project")"
  EXTENSION="${FILENAME##*.}"
  FILENAME="${FILENAME%.*}"

  if [[ -z $VERSION ]] ; then
    continue
  fi

  if [[ $PRGNAM == "pandoc" ]] ; then
    # currently causes an HTTP 500 on hackage.haskell.org
    continue
  fi

  if [[ -z $PRGNAM ]] ; then
    PRGNAM="$FILENAME"
  fi

  case $PRGNAM in
    henplus|vacation|picasa|sof-firmware|pyenv|t-prot)
      continue
      ;;
    python2-setuptools-scm|python2-pkgconfig)
      # pinned to last version which supported python2.
      continue
      ;;
    *l10n*|prosody-mod-*)
      # handled separately
      continue
      ;;
    zulu-openjdk6|zulu-openjdk7)
      continue
      ;;
  esac

  if [[ $WITH_HASKELL != "yes" ]] ; then
    case $PRGNAM in
      haskell-ShellCheck) ;;
      haskell-*|happy|ghc) continue ;;
    esac
  fi

  if [[ $EXTENSION == hint ]] ; then
    printf "Checking for updates of %s. Currently %s (non-maintainer)\n" "$PRGNAM" "$VERSION"
  else
    if [[ -e "$HINTS_DIR/$PRGNAM.hint" ]] ; then
      # shellcheck source=/dev/null
      . "$HINTS_DIR/$PRGNAM.hint"
    fi

    printf "Checking for updates of %s. Currently %s\n" "$PRGNAM" "$VERSION"
  fi

  if [[ $PRGNAM == binfmt-support ]] ; then
    CURRENT="$(curl_fetch -H "Accept: application/json" "https://gitlab.com/api/v4/projects/22757105/repository/tags" | jq -r '.[0] | .name')"
  elif [[ $PRGNAM == eclipse-cpp ]] || [[ $PRGNAM == eclipse-java ]] || [[ $PRGNAM == eclipse-jee ]] || [[ $PRGNAM == eclipse-php ]] ; then
    # don't fail the whole run if eclipse.org is down or showing its maintenance page
    if ! CURRENT="$(w3m_fetch "https://www.eclipse.org/downloads/packages/" | sed '/^Eclipse /!d' | sed -n '/^Eclipse IDE.*Packages/p' | sed 's/^Eclipse \(.*\) R Packages.*$/\1/;s/-//g;s/IDE //')" || [[ -z ${CURRENT//[[:space:]]/} ]] ; then
      printf "Latest version of %s: unknown (eclipse lookup failed)\n" "$PRGNAM"
      continue
    fi

    if [[ $CURRENT == "202606" ]] ; then
      CURRENT="4.40"
    elif [[ $CURRENT == "202603" ]] ; then
      CURRENT="4.39"
    fi
  elif [[ $PRGNAM == emailrelay ]]; then
    CURRENT="$(w3m_fetch "https://sourceforge.net/projects/emailrelay/files/emailrelay/" | sed -n '/^     Name/,$p' | sed -n '3p' | sed 's/^[[:space:]]*//' | sed 's/\([^ ]*\).*$/\1/')"
  elif [[ $PRGNAM == forgejo-cli ]]; then
    # don't fail the whole run if codeberg.org is down
    if ! CURRENT="$(curl_fetch https://codeberg.org/api/v1/repos/forgejo-contrib/forgejo-cli/tags | jq -r '.[0] | .name' | sed 's/^v//')" || [[ -z ${CURRENT//[[:space:]]/} ]] || [[ $CURRENT == null ]] ; then
      printf "Latest version of %s: unknown (codeberg lookup failed)\n" "$PRGNAM"
      continue
    fi
  elif [[ $PRGNAM == gajim ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" "https://gitlab.com/api/v4/projects/86419190/repository/tags" | jq -r '.[0] | .name')"
  elif [[ $PRGNAM == gitlab-cli ]] ; then
    CURRENT="$(curl_fetch -H "Accept: application/json" "https://gitlab.com/api/v4/projects/34675721/repository/tags" | jq -r '.[0] | .name' | sed 's/^v//')"
  elif [[ $PRGNAM == gopls ]]; then
    CURRENT="$(w3m_fetch https://pkg.go.dev/golang.org/x/tools/gopls?tab=versions | sed -n '/Versions in this module/,$p' | sed 's/^v0$//' | sed -n '/^v/{s/^v//p;q}')"
  elif [[ $PRGNAM == jenkins ]]; then
    CURRENT="$(w3m_fetch "https://mirrors.jenkins.io/war-stable/" | sed '1,/^Parent Directory/d' | sed '1d' | sed -n '1p' | cut -d' ' -f1 | sed 's/\/$//')"
  elif case "$PRGNAM" in haskell-*) true ;; cabal-install) true ;; pandoc) true ;; *) false ;; esac; then
    HACKAGENAME="${PRGNAM#"haskell-"}"
    CURRENT="$(xmllint --xpath "string((//*[local-name()='item']/*[local-name()='title']/text())[1])" <(curl_fetch "https://hackage.haskell.org/package/$HACKAGENAME.rss") | cut -d ' ' -f1)"
    CURRENT="${CURRENT#"$HACKAGENAME"-}"
  elif [[ $PRGNAM == pre-commit ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" https://pypi.org/pypi/pre-commit/json | jq -r '.info.version')"
  elif [[ $PRGNAM == python-axolotl-curve25519 ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" https://pypi.org/pypi/python-axolotl-curve25519/json | jq -r '.info.version')"
  elif [[ $PRGNAM == python3-cfgv ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" https://pypi.org/pypi/cfgv/json | jq -r '.info.version')"
  elif [[ $PRGNAM == python3-identify ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" https://pypi.org/pypi/identify/json | jq -r '.info.version')"
  elif [[ $PRGNAM == python-jeepney ]] || [[ $PRGNAM == python-css-parser ]] || [[ $PRGNAM == rfc6555 ]] ; then
    PYNAME="${PRGNAM#"python-"}"
    CURRENT="$(curl_fetch -H "Accept: application/json" "https://pypi.org/pypi/$PYNAME/json" | jq -r '.info.version')"
  elif [[ $PRGNAM == python-nbxmpp ]]; then
    CURRENT="$(curl_fetch -H "Accept: application/json" "https://gitlab.com/api/v4/projects/86419220/repository/tags" | jq -r '.[0] | .name')"
  elif case "$PRGNAM" in rubygem*) true ;; *) false ;; esac; then
    GEMNAME="${PRGNAM#"rubygem-"}"
    CURRENT="$(curl_fetch "https://rubygems.org/api/v1/gems/$GEMNAME.json" | jq -r '.version')"
  elif [[ $PRGNAM == run-one ]]; then
    CURRENT="$(w3m_fetch "https://launchpad.net/run-one/+download" | sed '/^[[:digit:]\.]* release from the .* series/!d' | head -n1 | sed 's/^\([[:digit:]\.]*\) .*$/\1/')"
  elif [[ $PRGNAM == stfl ]]; then
    CURRENT="$(curl_fetch -H "User-Agent: firefox" -H 'Accept: application/json' https://repology.org/api/v1/project/stfl | jq -r '.[].version' | sort -u | sort -V | grep -v r4 | grep -v bbb2404 | grep -v unstable | grep -v 2024\.12\.24 | sed -n '$p' || true)"
  elif [[ $PRGNAM == vuescan ]]; then
    CURRENT="$(curl_fetch https://raw.githubusercontent.com/Homebrew/homebrew-cask/master/Casks/v/vuescan.rb | sed -n '/version /p' | sed "s/^[[:space:]]*//;s/'//g" | sed 's/"//g' | cut -d ' ' -f2)"
  elif [[ $PRGNAM =~ ^zulu-openjdk[0-9]+$ ]] ; then
    MAJOR="${PRGNAM#zulu-openjdk}"
    CURRENT="$(
      curl_fetch "https://api.azul.com/metadata/v1/zulu/packages/?java_version=$MAJOR&os=linux-glibc&arch=x86&hw_bitness=64&archive_type=tar.gz&java_package_type=jdk&javafx_bundled=false&release_status=ga&availability_types=CA&latest=true" |
        jq -er '
          [.[] | select(.name | test("-ca-jdk.*-linux_x64\\.tar\\.gz$"))]
          | if length == 0 then error("No matching Zulu JDK")
            else max_by(.java_version) | .java_version | join(".")
            end
        '
    )"
  else
    USER="$(
      case $PRGNAM in
                   actionlint) printf "%s\\n" "rhysd" ;;
                    alacritty) printf "%s\\n" "alacritty" ;;
               appstream-glib) printf "%s\\n" "hughsie" ;;
                         buku) printf "%s\\n" "jarun" ;;
                     bukubrow) printf "%s\\n" "SamHH" ;;
                   containerd) printf "%s\\n" "containerd" ;;
                   css-parser) printf "%s\\n" "ebook-utils" ;;
                           cw) printf "%s\\n" "lucagrulla" ;;
                        ddbsh) printf "%s\\n" "awslabs" ;;
                       disper) printf "%s\\n" "apeyser" ;;
                     dropbear) printf "%s\\n" "mkj" ;;
                docker-buildx) printf "%s\\n" "docker" ;;
                   docker-cli) printf "%s\\n" "docker" ;;
                       docker) printf "%s\\n" "moby" ;;
                 hadolint-bin) printf "%s\\n" "hadolint" ;;
                    early-ssh) printf "%s\\n" "gheja" ;;
                          exa) printf "%s\\n" "ogham" ;;
                          eza) printf "%s\\n" "eza-community" ;;
                           fd) printf "%s\\n" "sharkdp" ;;
                    fleet-bin) printf "%s\\n" "fleetdm" ;;
                        fwupd) printf "%s\\n" "fwupd" ;;
                          fzf) printf "%s\\n" "junegunn" ;;
                      ghostty) printf "%s\\n" "ghostty-org" ;;
                     git-fame) printf "%s\\n" "casperdcl" ;;
                golangci-lint) printf "%s\\n" "golangci" ;;
                        gonzo) printf "%s\\n" "control-theory" ;;
                   imapfilter) printf "%s\\n" "lefcha" ;;
                        jsawk) printf "%s\\n" "micha" ;;
                  json-parser) printf "%s\\n" "json-parser" ;;
                   kde1-*|qt1) printf "%s\\n" "KDE" ;;
             libreadline-java) printf "%s\\n" "aclemons" ;;
                      libjcat) printf "%s\\n" "hughsie" ;;
                    libpathrs) printf "%s\\n" "cyphar" ;;
                    libsmbios) printf "%s\\n" "dell" ;;
                      libxmlb) printf "%s\\n" "hughsie" ;;
                     newsboat) printf "%s\\n" "newsboat" ;;
                 node-xoauth2) printf "%s\\n" "andris9" ;;
                   noto-emoji) printf "%s\\n" "googlefonts" ;;
                  osquery-bin) printf "%s\\n" "osquery" ;;
                 pay-respects) printf "%s\\n" "iffse" ;;
                         pnpm) printf "%s\\n" "pnpm" ;;
                         prek) printf "%s\\n" "j178" ;;
                python-argopt) printf "%s\\n" "casperdcl" ;;
               python-axolotl) printf "%s\\n" "tgalal" ;;
     python-mysql-replication) printf "%s\\n" "julien-duponchelle" ;;
           python-precis-i18n) printf "%s\\n" "byllyfish" ;;
          python-unicodedata2) printf "%s\\n" "fonttools" ;;
           python2-selectors2) printf "%s\\n" "sethmlarson" ;;
                       qtpass) printf "%s\\n" "IJHack" ;;
             rbenv|ruby-build) printf "%s\\n" "rbenv" ;;
                        rtw88) printf "%s\\n" "lwfinger" ;;
                      ripgrep) printf "%s\\n" "BurntSushi" ;;
                       rlwrap) printf "%s\\n" "hanslub42" ;;
                  rootlesskit) printf "%s\\n" "rootless-containers" ;;
                         runc) printf "%s\\n" "opencontainers" ;;
                       rustup) printf "%s\\n" "rust-lang" ;;
                    slackroll) printf "%s\\n" "slackroll" ;;
                slack-osquery) printf "%s\\n" "aclemons" ;;
                         skim) printf "%s\\n" "skim-rs" ;;
              slack-libpurple) printf "%s\\n" "dylex" ;;
                    slackrepo) printf "%s\\n" "aclemons" ;;
              slackrepo-hints) printf "%s\\n" "aclemons" ;;
                      sslscan) printf "%s\\n" "rbsec" ;;
          svn-all-fast-export) printf "%s\\n" "svn-all-fast-export" ;;
                 tagainijisho) printf "%s\\n" "Gnurou" ;;
                 terraform-ls) printf "%s\\n" "hashicorp" ;;
                         tenv) printf "%s\\n" "tofuutils" ;;
                        tfenv) printf "%s\\n" "tfutils" ;;
                       tflint) printf "%s\\n" "terraform-linters" ;;
                      thefuck) printf "%s\\n" "nvbn" ;;
                         tini) printf "%s\\n" "krallin" ;;
                      tofuenv) printf "%s\\n" "tofuutils" ;;
                 ttf-mononoki) printf "%s\\n" "madmalik" ;;
                    typos-lsp) printf "%s\\n" "tekumara" ;;
                        typos) printf "%s\\n" "crate-ci" ;;
                        vtcol) printf "%s\\n" "phi-gamma" ;;
                       unison) printf "%s\\n" "bcpierce00" ;;
                       zizmor) printf "%s\\n" "zizmorcore" ;;
                            *) >&2 printf "Unknown program %s\\n" "$PRGNAM" && exit 1 ;;
      esac
    )"

    case $PRGNAM in
      appstream-glib|css-parser|ddbsh|disper|docker-cli|dropbear|exa|fwupd|fzf|imapfilter|jsawk|json-parser|libreadline-java|libjcat|libxmlb|newsboat|node-xoauth2|noto-emoji|pay-respects|python-axolotl|python-mysql-replication|qtpass|ruby-build|rustup|sslscan|svn-all-fast-export|slackrepo*|tagainijisho|unison|vtcol|skim)
        RESOURCE=tags
        FIELD=name
        ;;
      early-ssh|kde1-*|qt1|rtw88|slack-libpurple)
        RESOURCE=commits
        FIELD=sha
        ;;
      *)
        RESOURCE=releases
        FIELD=tag_name
        ;;
    esac

    REPO="$PRGNAM"
    if [[ $REPO == bukubrow ]]; then
      REPO="bukubrow-host"
    elif [[ $REPO == ddbsh ]]; then
      REPO="dynamodb-shell"
    elif [[ $REPO == docker-buildx ]]; then
      REPO="buildx"
    elif [[ $REPO == docker-cli ]]; then
      REPO="cli"
    elif [[ $REPO == docker ]]; then
      REPO="moby"
    elif [[ $REPO == hadolint-bin ]]; then
      REPO="hadolint"
    elif [[ $REPO == fleet-bin ]]; then
      REPO="fleet"
    elif [[ $REPO == libreadline-java ]]; then
      REPO="java-readline"
    elif [[ $REPO == node-xoauth2 ]]; then
      REPO="xoauth2"
    elif [[ $REPO == osquery-bin ]]; then
      REPO=osquery
    elif [[ $REPO == python-unicodedata2 ]] || [[ $REPO == python-argopt ]] || [[ $REPO == python-precis-i18n ]] || [[ $REPO == python2-selectors2 ]] ; then
      REPO=${REPO#python-}
      REPO=${REPO#python2-}
      if [[ $REPO == precis-i18n ]] ; then
        REPO=precis_i18n
      fi
    elif [[ $REPO == svn-all-fast-export ]]; then
      REPO="svn2git"
    elif [[ $REPO == ttf-mononoki ]]; then
      REPO="mononoki"
    fi

    JSON="$(curl_fetch --header "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/json" "https://api.github.com/repos/$USER/$REPO/$RESOURCE?per_page=100")"

    if [[ $REPO == alacritty ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.tag_name | contains("-rc") | not))')"
    elif [[ $REPO == buildx ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name | contains("-rc") | not))')"
    elif [[ $REPO == dropbear ]] ; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name | startswith("DROPBEAR_")))')"
    elif [[ $REPO == fwupd ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name | startswith("fwupd_") | not))')"
    elif [[ $REPO == noto-emoji ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name | startswith("v201") or startswith("v202") | not))')"
    elif [[ $REPO == pnpm ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r --arg major "${VERSION%%.*}" 'map(. | select(.tag_name | contains("-alpha") or contains("-rc") or contains("-beta") | not)) | map(select((.tag_name | ltrimstr("v") | split(".")[0] | tonumber) >= ($major | tonumber)))')"
    elif [[ $REPO == python-axolotl ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name == "v0.1.6" | not))')"
    elif [[ $REPO == osquery ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.prerelease != true))')"
    elif [[ $REPO == qtpass ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.name | contains("-rc") | not))')"
    elif [[ $REPO == terraform-ls ]]; then
      JSON="$(printf '%s\n' "$JSON" | jq -r 'map(. | select(.tag_name | contains("-beta") | not))')"
    fi

    CURRENT="$(printf '%s\n' "$JSON" | jq -r "first | .$FIELD" | sed 's/^v//')"

    if [[ $REPO == appstream-glib ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | sed -e 's/^appstream_glib_//' -e 's/_/./g')"
    elif [[ $REPO == disper ]] ; then
      CURRENT="${CURRENT#disper-}"
    elif [[ $REPO == dropbear ]] ; then
      CURRENT="${CURRENT#DROPBEAR_}"
    elif [[ $REPO == fleet ]] ; then
      CURRENT="${CURRENT#fleet-v}"
    elif [[ $REPO == slack-libpurple ]] || [[ $REPO == early-ssh ]] ; then
      CURRENT="git$(printf "%s\\n" "$CURRENT" | sed -e 's/^\(.\{7\}\).*/\1/')"
    elif case "$REPO" in kde1-*) true ;; *) false;; esac ; then
      CURRENT="1.1.2.git$(printf "%s\\n" "$CURRENT" | sed -e 's/^\(.\{7\}\).*/\1/')"
    elif [[ $REPO == moby ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | sed 's/^docker-v//')"
    elif [[ $REPO == newsboat ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | sed 's/^r//')"
    elif [[ $REPO == noto-emoji ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | sed 's/unicode13//' | tr -d -)"
      if [[ $CURRENT == "20200916_1" ]] ; then
        CURRENT="20200916"
      fi
    elif [[ $REPO == qt1 ]] ; then
      CURRENT="1.45.git$(printf "%s\\n" "$CURRENT" | sed -e 's/^\(.\{7\}\).*/\1/')"
    elif [[ $REPO == slackroll ]] ; then
      CURRENT="v$CURRENT"
    elif [[ $REPO == sslscan ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | sed 's/-rbsec$//' | sed 's/-beta/_beta/')"
    elif [[ $REPO == unicodedata2 ]] ; then
      CURRENT="$(printf '%s\n' "$CURRENT" | tr - _)"
    fi
  fi

  if [[ -z ${CURRENT//[[:space:]]/} ]] || [[ $CURRENT == null ]] ; then
    >&2 printf "Could not determine latest version for %s.\n" "$PRGNAM"
    exit 1
  fi

  if [[ $VERSION != "$CURRENT" ]] ; then
    >&2 printf "Update detected for %s. New Version '%s'\\n" "$PRGNAM" "$CURRENT"
  fi
done
