package org.meshchat.meshchat

import android.Manifest
import android.annotation.SuppressLint

/** Runtime access required by each operation; normal manifest grants are omitted. */
internal object RadioPermissionPolicy {
    // These are inlined permission strings, not framework method calls. The
    // supplied runtime SDK selects their use; unit tests cover API boundaries.
    @SuppressLint("InlinedApi")
    fun required(operation: String, sdk: Int): List<String> = when (operation) {
        "p2pDiscover", "p2pConnect", "p2pCreate" ->
            if (sdk >= 33) listOf(Manifest.permission.NEARBY_WIFI_DEVICES)
            else if (sdk >= 31) listOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)
            else listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        "bleScan" -> if (sdk >= 31)
            listOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
            else listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        "btListen" -> if (sdk >= 31)
            listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE)
            else emptyList()
        "btConnect" -> if (sdk >= 31)
            listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN)
            else emptyList()
        "btPeers", "bleConnect" -> if (sdk >= 31)
            listOf(Manifest.permission.BLUETOOTH_CONNECT)
            else emptyList()
        else -> throw IllegalArgumentException("Unknown radio operation")
    }

    fun missing(operation: String, sdk: Int, granted: Set<String>): List<String> {
        val permissions = required(operation, sdk).filterNot { it in granted }.toMutableList()
        // Android 12 requires a paired request even when upgrading an existing
        // approximate-location grant to the precise grant needed for P2P.
        if (sdk in 31..32 && Manifest.permission.ACCESS_FINE_LOCATION in permissions &&
            Manifest.permission.ACCESS_COARSE_LOCATION !in permissions) {
            permissions.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        }
        return permissions
    }
}
