#!/usr/bin/env bash
set -euo pipefail

# Synchronizes bucket/forgecue.json and bucket/forgecue-cli.json from an upstream
# KaranocaVe/forgecue GitHub Release's SHA256SUMS.txt.

REPO="KaranocaVe/forgecue"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ $# -ge 1 && -n "$1" ]]; then
  TAG="$1"
else
  CURL_AUTH=()
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    CURL_AUTH=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
  fi
  TAG="$(curl -fsSL -H "Accept: application/vnd.github+json" "${CURL_AUTH[@]+"${CURL_AUTH[@]}"}" \
    "https://api.github.com/repos/${REPO}/releases/latest" |
    python3 -c 'import sys, json; print(json.load(sys.stdin)["tag_name"])')"
fi

VERSION="${TAG#v}"
if [[ ! "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.]+)?$ ]]; then
  echo "Invalid version derived from tag '${TAG}'" >&2
  exit 1
fi

SUMS_URL="https://github.com/${REPO}/releases/download/${TAG}/SHA256SUMS.txt"
TMP_SUMS="$(mktemp)"
trap 'rm -f "$TMP_SUMS"' EXIT

echo "==> Fetching ${SUMS_URL}"
curl -fsSL "${SUMS_URL}" -o "${TMP_SUMS}"

extract_sha() {
  local asset="$1"
  local var_name="$2"
  local sha
  sha="$(awk -v target="${asset}" '$2 == target || $2 == "*" target { print $1; exit }' "${TMP_SUMS}")"
  if [[ ! "${sha}" =~ ^[0-9a-f]{64}$ ]]; then
    echo "Failed to find valid SHA-256 for asset '${asset}' in SHA256SUMS.txt" >&2
    exit 1
  fi
  printf -v "${var_name}" '%s' "${sha}"
}

APP_X64_ASSET="ForgeCue-win-x64-Portable.zip"
APP_ARM64_ASSET="ForgeCue-win-arm64-Portable.zip"
if ! grep -Fq "${APP_X64_ASSET}" "${TMP_SUMS}"; then
  APP_X64_ASSET="ForgeCue-${VERSION}-windows-x64.zip"
  APP_ARM64_ASSET="ForgeCue-${VERSION}-windows-arm64.zip"
fi

APP_X64_SHA=""
APP_ARM64_SHA=""
CLI_X64_SHA=""
CLI_ARM64_SHA=""

extract_sha "${APP_X64_ASSET}" APP_X64_SHA
extract_sha "${APP_ARM64_ASSET}" APP_ARM64_SHA
extract_sha "forgecue-${TAG}-x86_64-pc-windows-msvc.zip" CLI_X64_SHA
extract_sha "forgecue-${TAG}-aarch64-pc-windows-msvc.zip" CLI_ARM64_SHA

mkdir -p "${ROOT_DIR}/bucket"

cat > "${ROOT_DIR}/bucket/forgecue.json" <<JSON
{
    "version": "${VERSION}",
    "description": "Native Windows 11 Git forge notification client powered by Rust",
    "homepage": "https://github.com/${REPO}",
    "license": "MIT",
    "architecture": {
        "64bit": {
            "url": "https://github.com/${REPO}/releases/download/v${VERSION}/${APP_X64_ASSET}",
            "hash": "${APP_X64_SHA}"
        },
        "arm64": {
            "url": "https://github.com/${REPO}/releases/download/v${VERSION}/${APP_ARM64_ASSET}",
            "hash": "${APP_ARM64_SHA}"
        }
    },
    "shortcuts": [
        [
            "ForgeCue.exe",
            "ForgeCue"
        ]
    ],
    "checkver": {
        "github": "https://github.com/${REPO}"
    },
    "autoupdate": {
        "architecture": {
            "64bit": {
                "url": "https://github.com/${REPO}/releases/download/v\$version/ForgeCue-win-x64-Portable.zip"
            },
            "arm64": {
                "url": "https://github.com/${REPO}/releases/download/v\$version/ForgeCue-win-arm64-Portable.zip"
            }
        },
        "hash": {
            "url": "https://github.com/${REPO}/releases/download/v\$version/SHA256SUMS.txt"
        }
    }
}
JSON

cat > "${ROOT_DIR}/bucket/forgecue-cli.json" <<JSON
{
    "version": "${VERSION}",
    "description": "Cross-platform Git forge notification CLI powered by ForgeCue Core",
    "homepage": "https://github.com/${REPO}",
    "license": "MIT",
    "architecture": {
        "64bit": {
            "url": "https://github.com/${REPO}/releases/download/v${VERSION}/forgecue-v${VERSION}-x86_64-pc-windows-msvc.zip",
            "hash": "${CLI_X64_SHA}"
        },
        "arm64": {
            "url": "https://github.com/${REPO}/releases/download/v${VERSION}/forgecue-v${VERSION}-aarch64-pc-windows-msvc.zip",
            "hash": "${CLI_ARM64_SHA}"
        }
    },
    "bin": "forgecue.exe",
    "checkver": {
        "github": "https://github.com/${REPO}"
    },
    "autoupdate": {
        "architecture": {
            "64bit": {
                "url": "https://github.com/${REPO}/releases/download/v\$version/forgecue-v\$version-x86_64-pc-windows-msvc.zip"
            },
            "arm64": {
                "url": "https://github.com/${REPO}/releases/download/v\$version/forgecue-v\$version-aarch64-pc-windows-msvc.zip"
            }
        },
        "hash": {
            "url": "https://github.com/${REPO}/releases/download/v\$version/SHA256SUMS.txt"
        }
    }
}
JSON

python3 -m json.tool "${ROOT_DIR}/bucket/forgecue.json" >/dev/null
python3 -m json.tool "${ROOT_DIR}/bucket/forgecue-cli.json" >/dev/null
echo "==> Updated bucket/forgecue.json and bucket/forgecue-cli.json to v${VERSION}"
