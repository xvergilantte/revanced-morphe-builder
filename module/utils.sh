#!/system/bin/sh

RVPATH=/data/adb/rvpnm/${MODDIR##*/}.apk
. "$MODDIR/config"

ch_desc() {
	sed -i "s|^description=.*|description=${1}|" "$MODDIR/module.prop"
}

ch_desc_err() {
	ch_desc "⚠️ Needs reflash: '${1}'"
}

pmex() {
	OP=$(pm "$@" 2>&1 </dev/null)
	RET=$?
	echo "$OP"
	return $RET
}

get_app_version() {
	VERSION=$(dumpsys package "$PKG_NAME" 2>&1 | grep -m1 versionName=) VERSION="${VERSION#*=}"
	echo "$VERSION"
}

get_basepath() {
	BASEPATH=$(pmex path "$PKG_NAME")
	SVCL=$?

	BASEPATH=${BASEPATH##*:} BASEPATH=${BASEPATH%/*}
	echo "$BASEPATH"
	return $SVCL
}

umount_all() {
	su -M -c grep -F "$PKG_NAME" /proc/mounts | while read -r line; do
		mp=${line#* } mp=${mp%% *} mp=${mp%%\\*}
		su -M -c umount -l "${mp}"
	done
	am force-stop "$PKG_NAME" || :
}

get_mounts() {
	su -M -c grep -F "$PKG_NAME" /proc/mounts || :
}

mount_rv() {
	if [ ! -d "${1}/lib" ]; then
		ch_desc_err "Your installation got broken. Dont report this, consider using rvmm-zygisk-mount."
		return 2
	fi
	if [ ! -f "$RVPATH" ]; then
		ch_desc_err "Patched apk not found: '$RVPATH'"
		return 2
	fi
	VERSION=$(get_app_version)
	if [ "$VERSION" != "$PKG_VER" ] && [ "$VERSION" ]; then
		ch_desc_err "Version mismatch (installed:$VERSION, module:$PKG_VER)"
		return 2
	fi
	umount_all
	if ! OP=$(chcon u:object_r:apk_data_file:s0 "$RVPATH" 2>&1); then
		ch_desc_err "Error chcon: '$OP'"
		return 1
	fi
	# Mount in the global (master) namespace like customize.sh does.
	# A plain mount from service.sh can land in a namespace the app
	# never sees, so the patch looks dead after reboot until
	# action.sh is run from the manager, where it happens to work.
	if ! OP=$(su -M -c mount -o bind "$RVPATH" "${1}/base.apk" 2>&1); then
		ch_desc_err "Mount failed: '$OP'"
		return 1
	fi
	# Do not report success blindly: the bind mount must be visible
	# in the global namespace, otherwise the app keeps running stock.
	if ! su -M -c grep -Fq " ${1}/base.apk " /proc/mounts; then
		ch_desc_err "Mount not visible in global namespace"
		return 1
	fi
	am force-stop "$PKG_NAME"
	cp -f "$MODDIR/module.prop.orig" "$MODDIR/module.prop"
	return 0
}

mount_rv_now() {
	if ! BASEPATH=$(get_basepath); then
		ch_desc_err "App not installed: '$BASEPATH'"
		return 1
	fi
	mount_rv "$BASEPATH"
}
