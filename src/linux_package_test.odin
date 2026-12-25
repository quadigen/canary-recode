#+build !js
package main

import services "engine/services"
import "core:testing"

@(test)
linux_package_classification :: proc(t: ^testing.T) {
	mounted := "/tmp/.mount_kineAb/usr/lib/kinemium/kinemium"
	appimage := "/home/user/kinemium.AppImage"
	testing.expect_value(
		t,
		services.Linux_Package_Classify(mounted, appimage, "/tmp/.mount_kineAb", "", false),
		services.Linux_Package_Kind.AppImage,
	)
	testing.expect_value(
		t,
		services.Linux_Package_Classify(mounted, appimage, "/tmp/.mount_kine", "", false),
		services.Linux_Package_Kind.None,
	)
	testing.expect_value(
		t,
		services.Linux_Package_Classify("/opt/kinemium/kinemium", appimage, "/tmp/.mount_x", "", false),
		services.Linux_Package_Kind.None,
	)
	testing.expect_value(
		t,
		services.Linux_Package_Classify("/app/lib/kinemium/kinemium", "", "", "com.quadigen.Kinemium", true),
		services.Linux_Package_Kind.Flatpak,
	)
	testing.expect_value(
		t,
		services.Linux_Package_Classify("/opt/kinemium/kinemium", "", "", "com.quadigen.Kinemium", false),
		services.Linux_Package_Kind.None,
	)
}
