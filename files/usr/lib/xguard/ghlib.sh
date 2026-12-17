# Shell helpers for downloading GitHub release assets on OpenWrt (sourced by libexec/xguard/fetch and /update).
#
# Why not simply download github.com/<repo>/releases/download/...?  That address answers with a redirect whose
# headers are several KB long, and OpenWrt's uclient-fetch (which is also `wget` there) stalls on HTTPS responses
# with headers of about 5 KB and more: it ends with "Connection timed out" although nothing is blocked.
# GitHub's API gives the same files with short answers: ask the release (api.github.com/repos/<repo>/releases/...),
# take the asset's API address from it and download that with "Accept: application/octet-stream".
#
#   gh_dl <url> <file> [header]       download with uclient-fetch, else curl, else GNU wget; 0 = got a non-empty file
#   gh_release <repo> <tag|latest> <file>   save the release description (JSON)
#   gh_asset_url <release.json> <name>      print the API address of the asset called <name>

GH_TIMEOUT=${GH_TIMEOUT:-60}
GH_AGENT=${GH_AGENT:-xguard}

gh_dl() {
	local url="$1" out="$2" hdr="$3"
	rm -f "$out"
	if command -v uclient-fetch >/dev/null 2>&1; then
		if [ -n "$hdr" ]; then
			uclient-fetch -q -T "$GH_TIMEOUT" -U "$GH_AGENT" --header="$hdr" -O "$out" "$url" 2>/dev/null
		else
			uclient-fetch -q -T "$GH_TIMEOUT" -U "$GH_AGENT" -O "$out" "$url" 2>/dev/null
		fi
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	# a better HTTP client, when the router has one
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL -m "$GH_TIMEOUT" -A "$GH_AGENT" ${hdr:+-H "$hdr"} -o "$out" "$url" 2>/dev/null
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	if wget --version 2>&1 | grep -q 'GNU Wget'; then
		wget -q -T "$GH_TIMEOUT" -U "$GH_AGENT" ${hdr:+--header="$hdr"} -O "$out" "$url" 2>/dev/null
		[ -s "$out" ] && return 0
		rm -f "$out"
	fi
	return 1
}

gh_release() {
	local repo="$1" tag="$2" out="$3" path
	case "$tag" in ''|latest) path=latest;; *) path=tags/$tag;; esac
	GH_TIMEOUT=30 gh_dl "https://api.github.com/repos/$repo/releases/$path" "$out"
}

gh_asset_url() {
	# GitHub sends the JSON on ONE line: break it at braces and commas first
	tr '{},' '\n\n\n' < "$1" | awk -v want="$2" '
		/"url": *"https:\/\/api\.github\.com\/repos\/[^"]*\/releases\/assets\/[0-9]+"/ {
			if (match($0, /https:[^"]*/)) u = substr($0, RSTART, RLENGTH)
		}
		/"name": *"[^"]*"/ {
			if (match($0, /"name": *"[^"]*"/)) {
				s = substr($0, RSTART, RLENGTH); sub(/^"name": *"/, "", s); sub(/"$/, "", s)
				if (s == want && u != "") { print u; exit }
			}
		}'
}
