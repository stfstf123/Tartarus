#!/usr/bin/env bash
# We use strict mode so uninstall stops on real errors instead of leaving a partial cleanup state.
set -euo pipefail

# We keep package metadata centralized so uninstall matches install and dkms.conf naming.
PACKAGE_NAME="tartarus"
# We keep version explicit so we can remove the exact DKMS version this repository manages.
PACKAGE_VERSION="0.1"
# We use a shared modules-load location so uninstall can remove the boot autoload configured during install.
MODULES_LOAD_FILE="/etc/modules-load.d/${PACKAGE_NAME}.conf"

# We require root because DKMS removal, module unload, and /etc cleanup require elevated permissions.
if [[ "${EUID}" -ne 0 ]]; then
  # We re-exec through sudo so users can run one command without manually adding sudo.
  exec sudo bash "$0" "$@"
fi

# We use an explicit parser for /proc/modules so loaded-state checks are stable across grep regex variants.
is_module_loaded() {
  # We match the first column exactly to avoid false positives from similarly named modules.
  awk -v module_name="$1" '$1 == module_name { found = 1 } END { exit found ? 0 : 1 }' /proc/modules
}

# We remove boot autoload configuration so reboots no longer auto-load this module after uninstall.
rm -f "${MODULES_LOAD_FILE}"
# We print cleanup status so users can verify that persistent autoload was removed.
echo "Removed boot autoload config ${MODULES_LOAD_FILE}."

# We remove the current managed DKMS version from all installed kernels as the primary uninstall action.
dkms remove -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}" --all >/dev/null 2>&1 || true

# We prune any remaining stale versions so uninstall fully cleans this module family.
mapfile -t KNOWN_VERSIONS < <(dkms status -m "${PACKAGE_NAME}" 2>/dev/null | awk -F'[:,/ ]+' '{print $2}' | sort -u)
for version in "${KNOWN_VERSIONS[@]}"; do
  # We skip empty parse artifacts from defensive parsing of dkms status output.
  [[ -z "${version}" ]] && continue
  # We remove leftover versions to avoid abandoned DKMS registrations.
  dkms remove -m "${PACKAGE_NAME}" -v "${version}" --all >/dev/null 2>&1 || true
done

# We attempt unload after DKMS cleanup so a successful unload cannot be immediately followed by a re-autoload from on-disk module files.
if is_module_loaded "${PACKAGE_NAME}"; then
  # We capture modprobe stderr so users can see why unload failed instead of silently losing diagnostics.
  if unload_error="$(modprobe -r "${PACKAGE_NAME}" 2>&1)"; then
    # We confirm unload success so users know the running kernel no longer has the driver active.
    echo "Unloaded module ${PACKAGE_NAME}."
  else
    # We fall back to rmmod because dkms removal may delete module files that modprobe expects while the module is still resident in memory.
    if unload_error_rmmod="$(rmmod "${PACKAGE_NAME}" 2>&1)"; then
      # We confirm fallback success so users know runtime unload still completed despite modprobe lookup failure.
      echo "Unloaded module ${PACKAGE_NAME} via rmmod fallback."
    else
      # We surface both errors so users can distinguish lookup failures from true in-use unload failures.
      echo "Warning: Could not unload module ${PACKAGE_NAME}: modprobe error='${unload_error}' ; rmmod error='${unload_error_rmmod}'" >&2
    fi
  fi
fi

# We wait briefly so userspace hotplug can settle before the final loaded-state check.
sleep 1

# We verify the final loaded state so users get explicit guidance when runtime removal did not happen.
if is_module_loaded "${PACKAGE_NAME}"; then
  # We warn when module remains active so users understand why the UI can still work in the current boot.
  echo "Warning: Module ${PACKAGE_NAME} is still loaded (or was auto-reloaded)." >&2
  # We explain reboot behavior so users know the driver will still be gone after restart due to removed DKMS/autoload config.
  echo "Hint: Reboot to fully clear the currently loaded module instance." >&2
fi

# We print a short success message so users know uninstall and cleanup completed.
echo "DKMS uninstall complete for ${PACKAGE_NAME}."
