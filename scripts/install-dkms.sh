#!/usr/bin/env bash
# We use strict mode so installation stops on the first failure instead of leaving a partial DKMS state.
set -euo pipefail

# We centralize package metadata here so the script and dkms.conf stay aligned.
PACKAGE_NAME="tartarus"
# We keep the version explicit because DKMS source directory naming is versioned.
PACKAGE_VERSION="0.1"
# We resolve the repository root from this script location so the command works from any current directory.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# We compute the DKMS source destination once to avoid duplicated path logic below.
DKMS_SOURCE_DIR="/usr/src/${PACKAGE_NAME}-${PACKAGE_VERSION}"
# We keep the modules-load path in one variable so install/uninstall flows can share the same location consistently.
MODULES_LOAD_FILE="/etc/modules-load.d/${PACKAGE_NAME}.conf"

# We require root because /usr/src writes and dkms install/remove operations need elevated permissions.
if [[ "${EUID}" -ne 0 ]]; then
  # We re-exec through sudo so users can run one command without manually adding sudo.
  exec sudo bash "$0" "$@"
fi

# We remove an existing source tree to ensure copied sources always reflect the current checkout.
rm -rf "${DKMS_SOURCE_DIR}"
# We recreate the DKMS source path before copying the repository content into place.
mkdir -p "${DKMS_SOURCE_DIR}"
# We copy repository files recursively so DKMS can build directly from /usr/src as expected.
cp -a "${REPO_ROOT}/." "${DKMS_SOURCE_DIR}/"

# We enumerate known DKMS versions so upgrades can clean up stale versions automatically.
mapfile -t KNOWN_VERSIONS < <(dkms status -m "${PACKAGE_NAME}" 2>/dev/null | awk -F'[:,/ ]+' '{print $2}' | sort -u)
# We prune only non-current versions so reruns do not unnecessarily uninstall the active target version.
for version in "${KNOWN_VERSIONS[@]}"; do
  # We skip empty parse artifacts from defensive parsing of dkms status output.
  [[ -z "${version}" ]] && continue
  # We keep the current package version in place and only remove outdated versions.
  [[ "${version}" == "${PACKAGE_VERSION}" ]] && continue
  # We remove stale versions to avoid version pile-up across upgrades.
  dkms remove -m "${PACKAGE_NAME}" -v "${version}" --all >/dev/null 2>&1 || true
done

# We try to register the current version and tolerate the "already added" case on reruns.
dkms add -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}" >/dev/null 2>&1 || true
# We force installation to rebuild/reinstall from refreshed sources even when this version already exists.
dkms install -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}" --force

# We load the module immediately so users can run the UI right after installation without a manual modprobe step.
if modprobe "${PACKAGE_NAME}"; then
  # We print the load status so install output clearly confirms runtime availability.
  echo "Loaded module ${PACKAGE_NAME}."
else
  # We warn instead of hard-failing because DKMS install already succeeded and users may be installing on systems without the hardware attached.
  echo "Warning: Could not load module ${PACKAGE_NAME} now. You can retry with: sudo modprobe ${PACKAGE_NAME}" >&2
fi

# We persist module autoload so reboots keep the driver available without requiring a manual modprobe.
printf "%s\n" "${PACKAGE_NAME}" > "${MODULES_LOAD_FILE}"
# We confirm where autoload was configured so users can audit or manage the setting later.
echo "Configured boot autoload in ${MODULES_LOAD_FILE}."

# We print a short success message so users know the streamlined flow completed.
echo "DKMS install complete for ${PACKAGE_NAME}-${PACKAGE_VERSION}."
