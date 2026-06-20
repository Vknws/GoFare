# GoFare Hardware Integration Setup Guide

This guide explains how to integrate RC522 RFID reader and NEO6MV2 GPS module with your GoFare Flutter application.

## Hardware Components

### 1. RC522 RFID Reader Module
- **Purpose**: Read passenger RFID cards for tap-in/tap-out
- **Communication**: SPI interface
- **Operating Voltage**: 3.3V
- **Range**: 2-3 cm

### 2. NEO6MV2 GPS Module
- **Purpose**: Track vehicle location in real-time
- **Communication**: UART (Serial)
- **Operating Voltage**: 3.3V
- **Accuracy**: 2.5m CEP

### 3. ESP32 Development Board
- **Purpose**: Microcontroller to interface with RFID and GPS
- **WiFi**: Built-in for communication with Flutter app
- **GPIO**: Multiple pins for hardware connections

## Hardware Connections

### RC522 RFID Reader to ESP32
```
RC522    ESP32
VCC  ->  3.3V
GND  ->  GND
RST  ->  GPIO 4
MISO ->  GPIO 19
MOSI ->  GPIO 23
SCK  ->  GPIO 18
SDA  ->  GPIO 5
```

### NEO6MV2 GPS Module to ESP32
```
NEO6MV2  ESP32
VCC   ->  3.3V
GND   ->  GND
TX    ->  GPIO 16 (RX2)
RX    ->  GPIO 17 (TX2)
```

## Software Setup

### 1. ESP32 Arduino IDE Setup

1. **Install Arduino IDE** (version 1.8.19 or later)
2. **Install ESP32 Board Package**:
   - Go to File → Preferences
   - Add this URL to Additional Board Manager URLs:
     ```
     https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json
     ```
   - Go to Tools → Board → Boards Manager
   - Search for "ESP32" and install "ESP32 by Espressif Systems"

3. **Install Required Libraries**:
   - Go to Tools → Manage Libraries
   - Install these libraries:
     - **MFRC522** by Miguel Balboa
     - **TinyGPS++** by Mikal Hart
     - **ArduinoJson** by Benoit Blanchon

### 2. Configure ESP32 Code

1. **Open the ESP32 code** (`hardware/esp32_go_fare.ino`)
2. **Update WiFi credentials**:
   ```cpp
   const char* ssid = "YOUR_WIFI_SSID";
   const char* password = "YOUR_WIFI_PASSWORD";
   ```
3. **Update server URL**:
   ```cpp
   const char* serverUrl = "http://YOUR_FLUTTER_APP_IP:8080";
   ```

### 3. Flutter App Configuration

1. **Add dependencies** to `pubspec.yaml`:
   ```yaml
   dependencies:
     google_maps_flutter: ^2.5.0
     geolocator: ^10.1.0
     permission_handler: ^11.0.1
   ```

2. **Update CircuitDigest API key** in `gps_tracking_service.dart`:
   ```dart
   static const String _apiKey = 'YOUR_CIRCUITDIGEST_API_KEY';
   ```

3. **Configure Google Maps** (for Android):
   - Get Google Maps API key from [Google Cloud Console](https://console.cloud.google.com/)
   - Add to `android/app/src/main/AndroidManifest.xml`:
     ```xml
     <meta-data android:name="com.google.android.geo.API_KEY"
                android:value="YOUR_GOOGLE_MAPS_API_KEY"/>
     ```

## CircuitDigest GeoLinker Integration

### 1. Get API Key
1. Visit [CircuitDigest Cloud](https://www.circuitdigest.cloud/)
2. Sign up for an account
3. Navigate to GeoLinker GPS Visualizer
4. Generate your API key

### 2. API Endpoints Used
- **POST** `/geolinker` - Send GPS location data
- **GET** `/geolinker/history` - Get location history
- **GET** `/geolinker/active` - Get active vehicle locations

### 3. Data Format
```json
{
  "device_id": "vehicle_001",
  "latitude": 14.5995,
  "longitude": 120.9842,
  "timestamp": "2024-01-15T10:30:00Z",
  "accuracy": 5.0,
  "speed": 25.0,
  "heading": 180.0,
  "metadata": {
    "vehicle_id": "vehicle_001",
    "source": "go_fare_app",
    "hardware": "neo6mv2"
  }
}
```

## Testing the Integration

### 1. Test RFID Reader
1. Upload the ESP32 code
2. Open Serial Monitor (115200 baud)
3. Bring an RFID card close to the reader
4. Check for card detection messages

### 2. Test GPS Module
1. Place GPS module in an open area
2. Wait for GPS fix (LED should stop blinking)
3. Check Serial Monitor for GPS coordinates
4. Verify location accuracy

### 3. Test Flutter App
1. Run the Flutter app
2. Navigate to Transport Operator Dashboard
3. Go to "Hardware Integration" tab
4. Check if vehicles appear on the map
5. Test RFID card registration

## Troubleshooting

### Common Issues

#### 1. RFID Reader Not Detecting Cards
- **Check connections**: Ensure all wires are properly connected
- **Check power**: Verify 3.3V supply to RC522
- **Check SPI**: Ensure correct GPIO pins for SPI communication
- **Test with known working card**: Try different RFID cards

#### 2. GPS Module Not Getting Fix
- **Location**: Move to open area with clear sky view
- **Antenna**: Ensure GPS antenna is not obstructed
- **Power**: Check 3.3V supply to GPS module
- **Wiring**: Verify TX/RX connections are correct

#### 3. WiFi Connection Issues
- **Credentials**: Double-check WiFi SSID and password
- **Signal**: Ensure strong WiFi signal
- **Network**: Check if network allows IoT devices

#### 4. Flutter App Not Receiving Data
- **IP Address**: Verify correct IP address in ESP32 code
- **Port**: Check if port 8080 is available
- **Firewall**: Ensure firewall allows connections
- **Network**: Ensure ESP32 and Flutter app are on same network

### Debug Steps

1. **Check Serial Monitor**: Look for error messages
2. **Test Individual Components**: Test RFID and GPS separately
3. **Network Connectivity**: Ping between ESP32 and Flutter app
4. **API Responses**: Check HTTP response codes
5. **Flutter Logs**: Check Flutter console for errors

## Advanced Configuration

### 1. Custom Card Types
Modify the ESP32 code to detect different card types:
```cpp
String getCardType(String cardId) {
  // Implement your card type detection logic
  if (cardId.startsWith("1234")) return "student";
  if (cardId.startsWith("5678")) return "senior";
  return "regular";
}
```

### 2. Multiple RFID Readers
Add support for multiple RFID readers:
```cpp
MFRC522 mfrc522_1(SS_PIN_1, RST_PIN_1);
MFRC522 mfrc522_2(SS_PIN_2, RST_PIN_2);
```

### 3. Data Logging
Add SD card support for offline data logging:
```cpp
#include <SD.h>
#include <SPI.h>
```

## Security Considerations

1. **API Keys**: Store API keys securely, never commit to version control
2. **Network Security**: Use WPA2/WPA3 for WiFi networks
3. **Data Encryption**: Consider encrypting sensitive data in transit
4. **Access Control**: Implement proper authentication for API endpoints

## Performance Optimization

1. **GPS Update Rate**: Adjust GPS reading frequency based on needs
2. **RFID Debouncing**: Implement proper debouncing for card reads
3. **Data Caching**: Cache frequently accessed data
4. **Network Efficiency**: Batch multiple updates into single requests

## Maintenance

1. **Regular Updates**: Keep libraries and firmware updated
2. **Hardware Inspection**: Regularly check connections and components
3. **Performance Monitoring**: Monitor system performance and memory usage
4. **Backup Configuration**: Keep backup of working configurations

## Support

For technical support:
- **CircuitDigest**: [CircuitDigest Cloud Support](https://www.circuitdigest.cloud/)
- **ESP32**: [Espressif Documentation](https://docs.espressif.com/)
- **Flutter**: [Flutter Documentation](https://docs.flutter.dev/)

## License

This hardware integration code is provided as-is for educational and development purposes. Please ensure compliance with local regulations and hardware manufacturer licenses.
