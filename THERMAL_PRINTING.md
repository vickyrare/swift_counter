# Thermal receipt printing

SwiftCounter sends ESC/POS receipts to a Wi-Fi printer over TCP. The initial integration supports network printers only; Bluetooth printing is intentionally deferred.

## Configure a printer

1. Put the Android device running SwiftCounter and the printer on the same Wi-Fi network.
2. In SwiftCounter, open **Settings** → **Receipt printer**.
3. Enter the printer's IP address, keep the default TCP port `9100` unless the printer specifies another port, and choose 58 mm or 80 mm paper.
4. Tap **Print test receipt**. A success message only confirms that SwiftCounter sent the data; verify the rendered receipt at the printer.

## Test with StaticPrint

1. Install and open **StaticPrint: Printer Emulator** on a second Android device; do not run it on the POS device.
2. Set its connection mode to Wi-Fi/TCP, select the required 58 mm or 80 mm width, and start its listener.
3. Copy the IP address it displays. StaticPrint listens on port `9100` by default.
4. Make sure SwiftCounter and StaticPrint are on the same local network; mobile-data-only devices cannot reach each other.
5. Enter that address in SwiftCounter's printer settings, then tap **Print test receipt**. StaticPrint should display the receipt preview.

StaticPrint does not reliably accept a print connection from another app on the same Android device, including at `127.0.0.1`. Use two devices on the same Wi-Fi and enter the IP displayed by StaticPrint on the second device. If that still fails, check that the Wi-Fi does not have client/AP isolation enabled.

The printer configuration is stored locally on the POS device and separately for each vendor account. It is not uploaded to Firestore.
