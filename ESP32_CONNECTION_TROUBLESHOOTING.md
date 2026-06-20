# ESP32 Connection Troubleshooting Guide

## 🚨 Current Issue: All IP Addresses Timing Out

The timeout errors indicate a **network connectivity problem**, not an IP address issue. Here's how to fix it:

## 🔍 **Step-by-Step Diagnosis**

### **1. Check ESP32 Hardware Status**

**Power & Connections:**
- ✅ ESP32 is powered on (LED should be on)
- ✅ USB cable connected (for programming/monitoring)
- ✅ NEO6MV2 GPS module connected to GPIO 16/17
- ✅ RC522 RFID reader connected to GPIO 4/5

**Serial Monitor Check:**
1. Open Arduino IDE
2. Connect ESP32 via USB
3. Open Serial Monitor (Tools → Serial Monitor)
4. Set baud rate to **115200**
5. Look for these messages:

```
=== RFID Reader Diagnostics ===
Testing RFID reader connection...
✅ RFID Reader: Communication established!
Version: 0x92
✅ RFID Reader: Self-test PASSED
✅ RFID Reader: Ready for card detection
=== End Diagnostics ===
Connecting to WiFi...
WiFi connected!
IP address: 192.168.4.1
=== Time Synchronization ===
✅ Time synchronized successfully!
Current Philippines time:
Date: 2024-01-15
Time: 14:30:25
=== End Time Setup ===
Initializing GPS...
Web server started on port 8080
GoFare Hardware Integration Ready!
🚀 PRODUCTION MODE - RFID cards will be sent to Flutter app
Place an RFID card near the reader...
```

### **2. Check Phone WiFi Connection**

**WiFi Settings:**
1. Go to phone's WiFi settings
2. Look for network: **`ESP32Hotspot`**
3. Connect with the password set in `hardware/esp32_go_fare.ino` (and `ESP32_HOTSPOT_PASSWORD` in `.env`)
4. Verify connection shows **"Connected"**

**If ESP32Hotspot not visible:**
- ESP32 may not be creating hotspot
- Check ESP32 serial monitor for WiFi errors
- Try restarting ESP32

### **3. Test Basic Network Connectivity**

**Use the Network Test Tool:**
1. Go to **Hardware Test** → **"Test Network Connectivity"**
2. This will test basic socket connections
3. Look for results like:
   ```
   Testing 192.168.4.1... ✅ CONNECTED
   Testing 8.8.8.8... ✅ INTERNET OK
   ```

### **4. Check ESP32 Web Server**

**Manual Browser Test:**
1. Connect phone to ESP32Hotspot
2. Open phone browser
3. Try these URLs:
   - `http://192.168.4.1:8080/gps`
   - `http://192.168.4.1:8080/rfid`

**Expected Response:**
```json
{
  "gps_available": true,
  "gps_data": {
    "latitude": 14.5995,
    "longitude": 120.9842,
    "speed": 0.0,
    "heading": 0.0,
    "accuracy": 5.0,
    "satellites": 8,
    "timestamp": "2024-01-15T14:30:25+08:00",
    "device_id": "ESP32_001"
  }
}
```

## 🔧 **Common Solutions**

### **Solution 1: ESP32 Not Creating Hotspot**
- **Cause**: WiFi credentials wrong or ESP32 not starting
- **Fix**: Check ESP32 code, restart ESP32

### **Solution 2: Phone Not Connected to ESP32Hotspot**
- **Cause**: Phone connected to different WiFi
- **Fix**: Disconnect from other WiFi, connect to ESP32Hotspot

### **Solution 3: ESP32 Web Server Not Running**
- **Cause**: Code error or ESP32 crashed
- **Fix**: Check serial monitor, restart ESP32

### **Solution 4: Firewall/Network Issues**
- **Cause**: Phone blocking connections
- **Fix**: Try different phone or disable firewall

## 🚀 **Quick Fix Checklist**

- [ ] ESP32 powered on and LED lit
- [ ] ESP32 serial monitor shows "WiFi connected!"
- [ ] ESP32 serial monitor shows "Web server started on port 8080"
- [ ] Phone connected to ESP32Hotspot WiFi
- [ ] Phone WiFi shows "Connected" to ESP32Hotspot
- [ ] Browser can access `http://192.168.4.1:8080/gps`
- [ ] Network connectivity test shows "CONNECTED"

## 📱 **Testing Tools Available**

1. **Network Connectivity Test** - Tests basic socket connections
2. **ESP32 Connection Test** - Tests GPS/RFID endpoints
3. **ESP32 IP Diagnostic** - Helps find correct IP address

## 🆘 **If Still Not Working**

**Check ESP32 Serial Monitor for Errors:**
- WiFi connection failures
- Web server startup errors
- GPS module communication issues
- RFID reader initialization problems

**Try These Steps:**
1. Restart ESP32 (power off/on)
2. Re-upload ESP32 code
3. Check all hardware connections
4. Try different USB cable
5. Test with different phone/device

The timeout issue is almost always a network connectivity problem, not a code issue. Once you establish basic connectivity, the GPS integration will work perfectly!



