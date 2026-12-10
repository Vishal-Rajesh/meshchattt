package org.meshchat.meshchat

import android.Manifest
import org.junit.Assert.assertEquals
import org.junit.Test

class RadioPermissionPolicyTest {
    @Test fun modernWifiDoesNotRequestLocation() {
        for (operation in listOf("p2pDiscover", "p2pConnect", "p2pCreate")) {
            assertEquals(listOf(Manifest.permission.NEARBY_WIFI_DEVICES), RadioPermissionPolicy.required(operation, 33))
            assertEquals(setOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION), RadioPermissionPolicy.required(operation, 32).toSet())
            assertEquals(listOf(Manifest.permission.ACCESS_FINE_LOCATION), RadioPermissionPolicy.required(operation, 30))
        }
    }
    @Test fun scanDoesNotRequireAdvertising() {
        assertEquals(setOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT), RadioPermissionPolicy.required("bleScan", 31).toSet())
        assertEquals(listOf(Manifest.permission.ACCESS_FINE_LOCATION), RadioPermissionPolicy.required("bleScan", 30))
    }
    @Test fun inspectingOrConnectingGattDoesNotRequestScanning() {
        for (operation in listOf("btPeers", "bleConnect")) {
            assertEquals(listOf(Manifest.permission.BLUETOOTH_CONNECT), RadioPermissionPolicy.required(operation, 31))
            assertEquals(emptyList<String>(), RadioPermissionPolicy.required(operation, 30))
        }
    }
    @Test fun listeningAndConnectingRequestOnlyTheirOwnCapabilities() {
        assertEquals(setOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE), RadioPermissionPolicy.required("btListen", 31).toSet())
        assertEquals(setOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), RadioPermissionPolicy.required("btConnect", 31).toSet())
        assertEquals(emptyList<String>(), RadioPermissionPolicy.required("btListen", 30))
    }
    @Test(expected = IllegalArgumentException::class) fun unknownOperationFailsClosed() {
        RadioPermissionPolicy.required("unknown", 36)
    }
    @Test fun approximateLocationUpgradeStillUsesAPairedRequest() {
        assertEquals(setOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
            RadioPermissionPolicy.missing("p2pDiscover", 31, setOf(Manifest.permission.ACCESS_COARSE_LOCATION)).toSet())
        assertEquals(emptyList<String>(), RadioPermissionPolicy.missing("p2pDiscover", 31,
            setOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)))
    }
}
