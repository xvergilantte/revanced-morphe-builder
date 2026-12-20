#!/system/bin/sh
MODDIR="$(dirname "$(readlink -f "$0")")"
export MODDIR
. "$MODDIR/utils.sh"

run() {
	until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 1; done
	until [ -d "/sdcard/Android" ]; do sleep 1; done

	while
		BASEPATH=$(get_basepath)
		SVCL=$?
		[ $SVCL = 20 ]
	do sleep 2; done

	if [ $SVCL != 0 ]; then
		ch_desc_err "App not installed: '$BASEPATH'. If this was unexpected, consider using rvmm-zygisk-mount."
		return
	fi
	sleep 4

	# One shot is not enough at boot: the package path can still be
	# settling (e.g. an update finishing) and a failed or invisible
	# mount used to leave the patch dead until action.sh was run by
	# hand. Retry for a bounded window, re-resolving the base path
	# each time, unless the failure is permanent (return 2) or the
	# user disabled the module via action in the meantime.
	ATTEMPT=0
	while :; do
		mount_rv "$BASEPATH"
		RC=$?
		if [ $RC = 0 ] || [ $RC = 2 ]; then return; fi
		ATTEMPT=$((ATTEMPT + 1))
		if [ $ATTEMPT -ge 15 ]; then return; fi
		if [ -f "$MODDIR/disabled_by_action" ]; then return; fi
		sleep 4
		NEWPATH=$(get_basepath)
		if [ $? = 0 ] && [ -n "$NEWPATH" ]; then BASEPATH=$NEWPATH; fi
	done
}

if [ -d "/data/adb/modules/rvmm-zygisk-mount/" ] && [ ! -f "/data/adb/modules/rvmm-zygisk-mount/disable" ]; then
	ch_desc "✅ Mounting is being handled by rvmm-zygisk-mount"
elif [ ! -f "$MODDIR/disabled_by_action" ]; then
	run
fi
