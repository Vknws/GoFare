/*
 * GoFare Hardware Integration - ESP32
 * 
 * This code integrates RC522 RFID reader and NEO6MV2 GPS module
 * with the GoFare Flutter application via HTTP API
 * 
 * Hardware Connections:
 * RC522 RFID Reader:
 * - VCC -> 3.3V
 * - GND -> GND
 * - RST -> GPIO 4
 * - MISO -> GPIO 19
 * - MOSI -> GPIO 23
 * - SCK -> GPIO 18
 * - SDA -> GPIO 5
 * 
 * NEO6MV2 GPS Module:
 * - VCC -> 3.3V
 * - GND -> GND
 * - TX -> GPIO 16 (RX2)
 * - RX -> GPIO 17 (TX2)
 * 
 * LED Indicator (Optional):
 * - Anode (+) -> GPIO 2 (with 220Ω resistor)
 * - Cathode (-) -> GND
 * Note: GPIO 2 is the built-in LED on most ESP32 boards
 *
 * Active Alarm Buzzer - High Current Blue driver module (Tap-in / Tap-out sound):
 * - VCC  -> 5V or 3.3V (per module specs)
 * - GND  -> GND
 * - I/O (IN) -> GPIO 15
 * Sounds on every passenger tap in and tap out. Active buzzer: GPIO HIGH = on, LOW = off.
 *
 * Required Libraries:
 * - MFRC522 (for RFID)
 * - TinyGPS++ (for GPS)
 * - WiFi (built-in)
 * - HTTPClient (built-in)
 * - ArduinoJson
 */

#include <WiFi.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <WebServer.h>
#include <ArduinoJson.h>
#include <MFRC522.h>
#include <TinyGPS++.h>
#include <time.h>

// GeoLinker Status Code Definitions (for direct HTTP implementation)
#define STATUS_SENT 1
#define STATUS_GPS_ERROR 2
#define STATUS_NETWORK_ERROR 3
#define STATUS_BAD_REQUEST_ERROR 4
#define STATUS_PARSE_ERROR 5
#define STATUS_INTERNAL_SERVER_ERROR 6
   
  // WiFi credentials — set before flashing; match ESP32_HOTSPOT_PASSWORD in app .env
 const char* ssid = "ESP32Hotspot";
 const char* password = "change-me";

   // WiFi credentials (home network — uncomment and set locally)
 //const char* ssid = "YourHomeSSID";
 //const char* password = "your-wifi-password";
 
 // Time configuration for Philippines (UTC+8)
 const int timeOffsetHours = 8; // Philippines is UTC+8
 const char* ntpServer = "pool.ntp.org";
 const long gmtOffset_sec = timeOffsetHours * 3600; // 8 hours in seconds
 const int daylightOffset_sec = 0; // Philippines doesn't observe daylight saving
 
 // GeoLinker Library Configuration — set before flashing; match GEOLINKER_API_KEY in app .env
 const char* geoLinkerApiKey = "your-geolinker-api-key";
 const char* geoLinkerDeviceId = "GoFare_tracker"; // Unique device identifier
const uint16_t geoLinkerUpdateInterval = 5;
 // Official POST URL (GeoLinker API v1 — not legacy `/geolinker` HTML path)
 const char* GEO_LINKER_API_URL = "https://www.circuitdigest.cloud/api/v1/geolinker";

   
  // Hardware pins
  #define RST_PIN 4
  #define SS_PIN 5
  #define GPS_RX_PIN 16
  #define GPS_TX_PIN 17
  #define LED_PIN 2  // LED indicator pin (GPIO 2 - built-in LED on most ESP32 boards)
  #define BUZZER_PIN 15  // Active alarm buzzer (High Current Blue module) - tap in/out sound
  #define BUZZER_BEEP_MS 200  // Beep duration (ms) - how long buzzer stays on per tap
  
// Initialize hardware
MFRC522 mfrc522(SS_PIN, RST_PIN);
HardwareSerial gpsSerial(2);
 TinyGPSPlus gps;
  
  // Web server
  WebServer server(8080);
   
 // Variables
 String lastCardId = "";
 unsigned long lastCardRead = 0;
 const unsigned long CARD_READ_INTERVAL = 3000; // 3 seconds - prevent accidental duplicates
 
// GeoLinker tracking
bool forceGeoLinkerEvent = false;

// LED indicator variables
unsigned long ledTurnOffTime = 0;
const unsigned long LED_ON_DURATION = 500; // LED stays on for 500ms after card read
  
  // Per-card tracking system
  struct CardState {
    String cardId;
    String tapState; // "tap_in" or "tap_out"
    unsigned long lastTapTime;
    bool dataSent;
  double lastLatitude;
  double lastLongitude;
  String lastLocationTimestamp;
  bool hasLocation;
  };
  
  CardState cardStates[10]; // Support up to 10 different cards
  int cardStateCount = 0;
  
  // Helper functions for per-card tracking
  CardState* findCardState(String cardId) {
    for (int i = 0; i < cardStateCount; i++) {
      if (cardStates[i].cardId == cardId) {
        return &cardStates[i];
      }
    }
    return nullptr;
  }
  
  CardState* addCardState(String cardId) {
    if (cardStateCount < 10) {
      cardStates[cardStateCount].cardId = cardId;
      cardStates[cardStateCount].tapState = "tap_out"; // Start with tap_out (first tap will be tap_in)
      cardStates[cardStateCount].lastTapTime = 0;
      cardStates[cardStateCount].dataSent = false;
    cardStates[cardStateCount].lastLatitude = 0.0;
    cardStates[cardStateCount].lastLongitude = 0.0;
    cardStates[cardStateCount].lastLocationTimestamp = "";
    cardStates[cardStateCount].hasLocation = false;
      return &cardStates[cardStateCount++];
    }
    return nullptr;
  }
  
  String getNextTapType(String cardId) {
    CardState* cardState = findCardState(cardId);
    if (cardState == nullptr) {
      // New card - first tap is always tap_in
      return "tap_in";
    } else {
      // Existing card - alternate between tap_in and tap_out
      return (cardState->tapState == "tap_in") ? "tap_out" : "tap_in";
    }
  }
  
  // Play a short beep on the active alarm buzzer (used for tap in and tap out)
  void playTapBeep() {
    digitalWrite(BUZZER_PIN, HIGH);
    delay(BUZZER_BEEP_MS);
    digitalWrite(BUZZER_PIN, LOW);
  }
  
  // Initialize NTP time synchronization for Philippines
  void initializeTime() {
    Serial.println("=== Time Synchronization ===");
    Serial.println("Configuring time for Philippines (UTC+8)...");
    
    // Configure time with NTP
    configTime(gmtOffset_sec, daylightOffset_sec, ntpServer);
    
    // Wait for time to be set
    Serial.println("Waiting for NTP time synchronization...");
    int attempts = 0;
    while (time(nullptr) < 1000000000 && attempts < 20) { // Wait up to 20 seconds
      delay(1000);
      attempts++;
      Serial.print(".");
    }
    
    if (time(nullptr) > 1000000000) {
      Serial.println();
      Serial.println("✅ Time synchronized successfully!");
      
      // Get current time
      time_t now = time(nullptr);
      struct tm* timeinfo = localtime(&now);
      
      Serial.println("Current Philippines time:");
      Serial.printf("Date: %04d-%02d-%02d\n", 
                    timeinfo->tm_year + 1900, 
                    timeinfo->tm_mon + 1, 
                    timeinfo->tm_mday);
      Serial.printf("Time: %02d:%02d:%02d\n", 
                    timeinfo->tm_hour, 
                    timeinfo->tm_min, 
                    timeinfo->tm_sec);
      Serial.printf("Day of week: %d (0=Sunday)\n", timeinfo->tm_wday);
    } else {
      Serial.println();
      Serial.println("❌ Time synchronization failed - using system time");
    }
    
    Serial.println("=== End Time Setup ===");
  }
   
   // GPS data
   struct GPSData {
     double latitude;
     double longitude;
     double speed;
     double course;
     bool valid;
     String timestamp;
   } currentGPS;
   
 void setup() {
   Serial.begin(115200);
   gpsSerial.begin(9600, SERIAL_8N1, GPS_RX_PIN, GPS_TX_PIN);
   
   // Initialize LED indicator
   pinMode(LED_PIN, OUTPUT);
   digitalWrite(LED_PIN, LOW); // Start with LED off
   Serial.println("✅ LED indicator initialized on GPIO " + String(LED_PIN));
   
   // Initialize active alarm buzzer (High Current Blue driver module)
   pinMode(BUZZER_PIN, OUTPUT);
   digitalWrite(BUZZER_PIN, LOW);  // Start silent
   Serial.println("✅ Active alarm buzzer initialized on GPIO " + String(BUZZER_PIN) + " (beeps on tap in/out)");
   
   // Initialize RFID
   SPI.begin();
   delay(100); // Give SPI time to initialize
   mfrc522.PCD_Init();
   delay(100); // Give RFID time to initialize
   
   // Test RFID reader
   Serial.println("=== RFID Reader Diagnostics ===");
   Serial.println("Testing RFID reader connection...");
   
   // Try multiple initialization attempts
   int initAttempts = 0;
   bool readerWorking = false;
   
   while (initAttempts < 3 && !readerWorking) {
     Serial.println("Initialization attempt " + String(initAttempts + 1));
     
     // Reset the reader
     mfrc522.PCD_Reset();
     delay(100);
     mfrc522.PCD_Init();
     delay(100);
     
     // Test communication
     byte version = mfrc522.PCD_ReadRegister(mfrc522.VersionReg);
     if (version != 0x00) {
       readerWorking = true;
       Serial.println("✅ RFID Reader: Communication established!");
       Serial.println("Version: 0x" + String(version, HEX));
     } else {
       Serial.println("❌ Attempt " + String(initAttempts + 1) + " failed");
       initAttempts++;
       delay(500);
     }
   }
   
   if (!readerWorking) {
     Serial.println("❌ RFID Reader: All initialization attempts failed");
     Serial.println("🔧 Check wiring connections!");
     Serial.println("   VCC → 3.3V (not 5V!)");
     Serial.println("   GND → GND");
     Serial.println("   RST → GPIO 4");
     Serial.println("   MISO → GPIO 19");
     Serial.println("   MOSI → GPIO 23");
     Serial.println("   SCK → GPIO 18");
     Serial.println("   SDA → GPIO 5");
   } else {
     // Test self-test
     if (mfrc522.PCD_PerformSelfTest()) {
       Serial.println("✅ RFID Reader: Self-test PASSED");
     } else {
       Serial.println("⚠️ RFID Reader: Self-test FAILED but communication works");
     }
     
     // Additional diagnostics
     Serial.println("RFID Reader Version: 0x" + String(mfrc522.PCD_ReadRegister(mfrc522.VersionReg), HEX));
     Serial.println("RFID Reader Status: 0x" + String(mfrc522.PCD_ReadRegister(mfrc522.Status1Reg), HEX));
     Serial.println("✅ RFID Reader: Ready for card detection");
   }
   
   Serial.println("=== End Diagnostics ===");
   
   // Test if we can detect any cards at startup
   Serial.println("Testing card detection...");
   if (mfrc522.PICC_IsNewCardPresent()) {
     Serial.println("Card detected at startup!");
   } else {
     Serial.println("No card detected at startup (this is normal)");
   }
   
   // Additional wiring test
   Serial.println("=== Wiring Test ===");
   Serial.println("RC522 Pin Connections:");
   Serial.println("VCC  → 3.3V");
   Serial.println("GND  → GND");
   Serial.println("RST  → GPIO 4");
   Serial.println("MISO → GPIO 19");
   Serial.println("MOSI → GPIO 23");
   Serial.println("SCK  → GPIO 18");
   Serial.println("SDA  → GPIO 5");
   Serial.println("===================");
   
  // Connect to WiFi with timeout
  Serial.println("=== WiFi Connection ===");
  Serial.println("Connecting to: " + String(ssid));
  WiFi.mode(WIFI_STA); // Set as station mode
  WiFi.begin(ssid, password);
  
  int wifiAttempts = 0;
  const int maxWifiAttempts = 30; // 30 seconds timeout
  
  while (WiFi.status() != WL_CONNECTED && wifiAttempts < maxWifiAttempts) {
    delay(1000);
    Serial.print(".");
    wifiAttempts++;
  }
  
  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("\n✅ WiFi connected!");
    Serial.print("IP address: ");
    Serial.println(WiFi.localIP());
    Serial.println("ℹ️ Set Flutter esp32BaseUrl (esp32_config.dart) to http://<this-ip>:8080");
    Serial.print("RSSI: ");
    Serial.print(WiFi.RSSI());
    Serial.println(" dBm");
  } else {
    Serial.println("\n❌ WiFi connection failed after 30 seconds!");
    Serial.println("⚠️ GeoLinker will not work without WiFi");
    Serial.println("🔧 Check:");
    Serial.println("   - WiFi SSID: " + String(ssid));
    Serial.println("   - WiFi password is correct");
    Serial.println("   - Router is powered on");
    Serial.println("   - ESP32 is in range");
    Serial.println("   - Will continue trying to reconnect...");
  }
  Serial.println("=== End WiFi Setup ===");
   
   // Initialize time synchronization for Philippines
   initializeTime();
   
   // Initialize GPS
   Serial.println("=== GPS Module Initialization ===");
   Serial.println("GPS Module: NEO6MV2");
   Serial.println("Serial Port: HardwareSerial(2)");
   Serial.println("Baud Rate: 9600");
   Serial.println("RX Pin: GPIO 16");
   Serial.println("TX Pin: GPIO 17");
   Serial.println("Initializing GPS serial communication...");
   delay(2000);
   
   // Test GPS serial communication
   Serial.println("Testing GPS serial communication...");
   int gpsBytes = 0;
   unsigned long testStart = millis();
   while (millis() - testStart < 3000) { // Test for 3 seconds
     if (gpsSerial.available() > 0) {
       gpsBytes += gpsSerial.available();
       gpsSerial.read(); // Discard test bytes
     }
     delay(10);
   }
   
   if (gpsBytes > 0) {
     Serial.println("✅ GPS serial communication: Working (" + String(gpsBytes) + " bytes received)");
     Serial.println("ℹ️ GPS may take 30-60 seconds to get satellite fix (cold start)");
     Serial.println("ℹ️ For faster fix, ensure GPS module has clear view of sky");
   } else {
     Serial.println("⚠️ GPS serial communication: No data received");
     Serial.println("🔧 Check GPS module connections:");
     Serial.println("   - VCC → 3.3V");
     Serial.println("   - GND → GND");
     Serial.println("   - TX → GPIO 16 (ESP32 RX2)");
     Serial.println("   - RX → GPIO 17 (ESP32 TX2)");
     Serial.println("   - Ensure GPS module is powered and in open area");
   }
   Serial.println("=== End GPS Setup ===");
   
   // Setup web server
   server.on("/rfid", handleRFIDRequest);
   server.on("/gps", handleGPSRequest);
   server.begin();
   Serial.println("Web server started on port 8080");
   
  Serial.println("GoFare Hardware Integration Ready!");
  Serial.println("🚀 PRODUCTION MODE - RFID cards will be sent to Flutter app");
  Serial.println("🌍 GeoLinker GPS tracking: Active");
  Serial.println("📍 GPS updates every " + String(geoLinkerUpdateInterval) + " seconds");
  Serial.println("📡 Device ID: " + String(geoLinkerDeviceId));
  Serial.println("🔑 API Key: " + String(geoLinkerApiKey).substring(0, 4) + "****");
  Serial.println("🌐 GeoLinker URL: https://www.circuitdigest.cloud/geolinker?device_id=" + String(geoLinkerDeviceId));
  Serial.println("Place an RFID card near the reader...");
 }
   
 void loop() {
   // Service app HTTP first so RFID/taps stay responsive during GeoLinker SSL work
   server.handleClient();

   // Drain GPS UART and update currentGPS before GeoLinker decisions.
   // (TinyGPS++ keeps the last fix; readGPS() does not "consume" it—running this first
   //  gives the freshest lat/lng for POSTs and avoids one-loop lag.)
   readGPS();

   // ==========================================
   //         GEO LINKER OPERATION (PRIORITY)
   // ==========================================
   
  // Check WiFi connection before running GeoLinker (non-blocking)
  static unsigned long lastWiFiCheck = 0;
  static bool isReconnecting = false;
  
  if (millis() - lastWiFiCheck > 5000) { // Check WiFi every 5 seconds
    if (WiFi.status() != WL_CONNECTED) {
      if (!isReconnecting) {
        Serial.println("⚠️ WiFi disconnected! Attempting reconnect...");
        isReconnecting = true;
        WiFi.disconnect();
        delay(100);
        WiFi.begin(ssid, password);
      }
      
      // Non-blocking check - don't wait in loop
      if (WiFi.status() == WL_CONNECTED) {
        Serial.println("\n✅ WiFi reconnected!");
        Serial.println("IP: " + WiFi.localIP().toString());
        isReconnecting = false;
      } else {
        // Show progress without blocking
        static int reconnectAttempts = 0;
        reconnectAttempts++;
        if (reconnectAttempts % 2 == 0) { // Print every 2 checks (10 seconds)
          Serial.print(".");
        }
        if (reconnectAttempts > 20) { // After 2 minutes, reset
          Serial.println("\n❌ WiFi reconnection timeout - will retry");
          reconnectAttempts = 0;
          isReconnecting = false;
        }
      }
    } else {
      // WiFi is connected, reset flags
      isReconnecting = false;
    }
    lastWiFiCheck = millis();
  }
   
  // Send GPS location to GeoLinker for tracking
  // GeoLinker will create waypoints for each location update (this is expected behavior)
  uint8_t geoLinkerStatus = 0;
  bool shouldForceGeoEvent = forceGeoLinkerEvent;
  
  // Track last update time for periodic sends
  static unsigned long lastGeoLinkerUpdate = 0;
  static bool firstUpdateSent = false;
  static bool firstUpdateAttempted = false; // Track if we've attempted first update (prevents loop)
  const unsigned long GEO_LINKER_UPDATE_INTERVAL = geoLinkerUpdateInterval * 1000; // Convert to milliseconds
  
  // Determine if we should send update:
  // 1. First location - send immediately
  // 2. Periodic update (every update interval)
  // 3. Forced by tap event
  bool shouldSendUpdate = false;
  
  if (shouldForceGeoEvent) {
    Serial.println("📍 GeoLinker: Forcing location update due to tap event");
    shouldSendUpdate = true;
  } else if (!firstUpdateAttempted) {
    // First location - send immediately (but only if GPS is valid)
    shouldSendUpdate = true;
    // Mark as attempted to prevent loop, even if GPS is not valid yet
    firstUpdateAttempted = true;
  } else {
    // Check if it's time for periodic update
    unsigned long timeSinceLastUpdate = millis() - lastGeoLinkerUpdate;
    if (timeSinceLastUpdate >= GEO_LINKER_UPDATE_INTERVAL || lastGeoLinkerUpdate == 0) {
      shouldSendUpdate = true;
    }
  }
  
  if (shouldSendUpdate && currentGPS.valid) {
    // Only print "first location update" message on the actual first successful send
    if (!firstUpdateSent) {
      Serial.println("📍 GeoLinker: Sending first location update");
      Serial.print("   Location: ");
      Serial.print(currentGPS.latitude, 6);
      Serial.print(", ");
      Serial.println(currentGPS.longitude, 6);
    } else {
      Serial.println("📍 GeoLinker: Sending location update...");
    }
    Serial.print("   GPS Valid: ");
    Serial.println(currentGPS.valid ? "Yes" : "No");
    Serial.print("   WiFi Connected: ");
    Serial.println(WiFi.status() == WL_CONNECTED ? "Yes" : "No");
    
    geoLinkerStatus = sendLocationToGeoLinker();
    lastGeoLinkerUpdate = millis();
    firstUpdateSent = true;
    if (shouldForceGeoEvent) {
      forceGeoLinkerEvent = false;
    }
  } else if (!currentGPS.valid) {
    // GPS not valid - don't send
    static unsigned long lastGPSWarning = 0;
    if (millis() - lastGPSWarning > 30000) { // Every 30 seconds
      Serial.println("⏸️ GeoLinker: GPS not valid - waiting for fix");
      Serial.print("   GPS location valid: ");
      Serial.println(gps.location.isValid() ? "Yes" : "No");
      Serial.print("   currentGPS.valid: ");
      Serial.println(currentGPS.valid ? "Yes" : "No");
      Serial.print("   Satellites: ");
      Serial.println(gps.satellites.value());
      if (gps.location.isValid()) {
        Serial.print("   Raw GPS Lat: ");
        Serial.print(gps.location.lat(), 6);
        Serial.print(", Lng: ");
        Serial.println(gps.location.lng(), 6);
      }
      lastGPSWarning = millis();
    }
  } else if (!shouldSendUpdate) {
    // Would send but conditions not met
    static unsigned long lastSkipMessage = 0;
    if (millis() - lastSkipMessage > 60000) {
      unsigned long timeSinceLastUpdate = millis() - lastGeoLinkerUpdate;
      Serial.print("⏸️ GeoLinker: Waiting for update interval (");
      Serial.print(timeSinceLastUpdate / 1000);
      Serial.print("s / ");
      Serial.print(geoLinkerUpdateInterval);
      Serial.println("s)");
      lastSkipMessage = millis();
    }
  }
  
  // Handle GeoLinker status codes
  static unsigned long lastGeoLinkerStatusPrint = 0;
  if (geoLinkerStatus > 0 && (millis() - lastGeoLinkerStatusPrint > 2000)) {
     Serial.print("[GeoLinker Status] ");
     
     switch(geoLinkerStatus) {
       case STATUS_SENT:
         Serial.println("✓ Data transmitted successfully to cloud!");
         break;
         
       case STATUS_GPS_ERROR:
         Serial.println("✗ GPS module connection error - Check wiring!");
         break;
         
       case STATUS_NETWORK_ERROR:
         Serial.println("! Network connectivity issue - Data buffered offline");
         Serial.println("   WiFi Status: " + String(WiFi.status() == WL_CONNECTED ? "Connected" : "Disconnected"));
         if (WiFi.status() == WL_CONNECTED) {
           Serial.println("   IP: " + WiFi.localIP().toString());
           Serial.println("   RSSI: " + String(WiFi.RSSI()) + " dBm");
         }
         break;
         
       case STATUS_BAD_REQUEST_ERROR:
         Serial.println("X Server rejected request - Check API key and data format");
         break;
         
       case STATUS_PARSE_ERROR:
         Serial.println("X GPS data parsing error - Invalid NMEA format");
         break;
         
       case STATUS_INTERNAL_SERVER_ERROR:
         Serial.println("X GeoLinker server internal error - Try again later");
         break;
         
       default:
         Serial.print("? Unknown status code: ");
         Serial.println(geoLinkerStatus);
         break;
     }
     lastGeoLinkerStatusPrint = millis();
   }
   
   // Read RFID cards
   readRFID();

   // Print status every 30 seconds
   static unsigned long lastStatusPrint = 0;
   if (millis() - lastStatusPrint > 30000) {
     Serial.println("=== System Status ===");
     Serial.println("WiFi: " + String(WiFi.status() == WL_CONNECTED ? "Connected" : "Disconnected"));
     if (WiFi.status() == WL_CONNECTED) {
       Serial.println("WiFi IP: " + WiFi.localIP().toString()); 
       Serial.println("WiFi RSSI: " + String(WiFi.RSSI()) + " dBm");
     }
    Serial.println("GPS: " + String(currentGPS.valid ? "Valid" : "No Fix"));
    if (currentGPS.valid) {
      Serial.println("GPS Location: " + String(currentGPS.latitude, 6) + ", " + String(currentGPS.longitude, 6));
      Serial.println("GPS Speed: " + String(currentGPS.speed, 1) + " km/h");
      Serial.println("GPS Satellites: " + String(gps.satellites.value()));
    } else {
      Serial.println("GPS Satellites: " + String(gps.satellites.value()));
      Serial.println("GPS Location Valid: " + String(gps.location.isValid() ? "Yes" : "No"));
    }
    Serial.println("RFID: Ready");
    Serial.println("Web Server: Running on port 8080");
    Serial.println("GeoLinker: Device ID " + String(geoLinkerDeviceId) + " - Updates every " + String(geoLinkerUpdateInterval) + "s");
    Serial.println("GeoLinker API Key: " + String(geoLinkerApiKey).substring(0, 4) + "****");
    Serial.println("GeoLinker URL: https://www.circuitdigest.cloud/geolinker?api_key=" + String(geoLinkerApiKey) + "&device_id=" + String(geoLinkerDeviceId));
    Serial.println("GeoLinker Status: Running (check Serial for status messages)");
     
     // Display current Philippines time
     time_t now = time(nullptr);
     struct tm* timeinfo = localtime(&now);
     Serial.printf("Philippines Time: %04d-%02d-%02d %02d:%02d:%02d (UTC+8)\n",
                   timeinfo->tm_year + 1900, 
                   timeinfo->tm_mon + 1, 
                   timeinfo->tm_mday,
                   timeinfo->tm_hour, 
                   timeinfo->tm_min, 
                   timeinfo->tm_sec);
     
     Serial.println("===================");
     lastStatusPrint = millis();
   }
    
    // Test RFID reader every 10 seconds
    static unsigned long lastRFIDTest = 0;
    if (millis() - lastRFIDTest > 10000) {
     Serial.println("🔍 RFID Test: Checking for cards...");
     
     // Check reader status
     byte version = mfrc522.PCD_ReadRegister(mfrc522.VersionReg);
     if (version == 0x00) {
       Serial.println("❌ RFID Test: Reader not responding!");
     } else {
       Serial.println("✅ RFID Test: Reader responding (Version: 0x" + String(version, HEX) + ")");
       
       if (mfrc522.PICC_IsNewCardPresent()) {
         Serial.println("🎯 RFID Test: Card detected!");
       } else {
         Serial.println("ℹ️ RFID Test: No card present");
       }
     }
      lastRFIDTest = millis();
    }
    
    // Turn off LED after duration expires
    if (ledTurnOffTime > 0 && millis() >= ledTurnOffTime) {
      digitalWrite(LED_PIN, LOW);
      ledTurnOffTime = 0; // Reset timer
    }
    
    delay(100);
  }
   
  void readGPS() {
    // Drain UART first; then read TinyGPS++ state once (recommended pattern).
    // Do NOT tie currentGPS.valid to "encode returned true but no fix on this sentence" —
    // that runs for GSV/GSA/etc. and incorrectly cleared the fix before.
    while (gpsSerial.available() > 0) {
      gps.encode(gpsSerial.read());
    }

    if (gps.location.isValid()) {
      double lat = gps.location.lat();
      double lng = gps.location.lng();

      if (lat != 0.0 && lng != 0.0 && lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0) {
        currentGPS.latitude = lat;
        currentGPS.longitude = lng;
        currentGPS.speed = gps.speed.kmph();
        currentGPS.course = gps.course.deg();
        currentGPS.valid = true;
        currentGPS.timestamp = getCurrentTimestamp();

        static unsigned long lastGPSPrint = 0;
        if (millis() - lastGPSPrint > 30000) {
          printGPSInfo();
          lastGPSPrint = millis();
        }
      } else {
        Serial.println("⚠️ GPS Warning: Valid flag but invalid coordinates (lat=" + String(lat, 6) + ", lng=" + String(lng, 6) + ")");
        currentGPS.valid = false;
      }
    } else {
      currentGPS.valid = false;
    }

    // Help distinguish: no wiring/baud vs. module talking but no sky fix
    static unsigned long lastGPSDiag = 0;
    if (!currentGPS.valid && (millis() - lastGPSDiag > 30000)) {
      lastGPSDiag = millis();
      Serial.println("--- GPS diagnostics (every 30s until fix) ---");
      Serial.print("   NMEA chars processed: ");
      Serial.println(gps.charsProcessed());
      Serial.print("   Checksum errors: ");
      Serial.println(gps.failedChecksum());
      Serial.print("   Sentences with fix: ");
      Serial.println(gps.sentencesWithFix());
      Serial.print("   Satellites (last GGA/GSV): ");
      Serial.println(gps.satellites.value());
      if (gps.charsProcessed() == 0) {
        Serial.println("   => No bytes decoded: check GPS TX -> GPIO16, GND, 3.3V, baud 9600 (try swapping TX/RX once).");
      } else if (gps.failedChecksum() > 0 && gps.sentencesWithFix() == 0) {
        Serial.println("   => Garbled data: wrong baud rate or electrical noise; try 4800/38400 if your module uses it.");
      } else if (gps.charsProcessed() > 0 && gps.sentencesWithFix() == 0) {
        Serial.println("   => NMEA OK but no fix: need clear sky / outdoor or active antenna; cold start can take several minutes.");
      }
      Serial.println("--- end GPS diagnostics ---");
    }

    static unsigned long lastGPSStatus = 0;
    if (millis() - lastGPSStatus > 60000) {
      if (!currentGPS.valid) {
        Serial.println("GPS Status: Waiting for satellite fix...");
        Serial.print("Satellites: ");
        Serial.println(gps.satellites.value());
        Serial.print("Location Valid: ");
        Serial.println(gps.location.isValid() ? "Yes" : "No");
        Serial.print("Date Valid: ");
        Serial.println(gps.date.isValid() ? "Yes" : "No");
        Serial.print("Time Valid: ");
        Serial.println(gps.time.isValid() ? "Yes" : "No");
        if (gps.location.isValid()) {
          Serial.print("Raw Lat: ");
          Serial.println(gps.location.lat(), 6);
          Serial.print("Raw Lng: ");
          Serial.println(gps.location.lng(), 6);
        }
      }
      lastGPSStatus = millis();
    }
  }
   
  void readRFID() {
    // Check for new cards
    if (!mfrc522.PICC_IsNewCardPresent()) {
      return;
    }
    
   Serial.println("Card detected! Attempting to read...");
    
    // Try multiple times to read the card
    int readAttempts = 0;
    bool cardReadSuccess = false;
    
    while (readAttempts < 3 && !cardReadSuccess) {
      Serial.println("Read attempt " + String(readAttempts + 1));
      
      // Select one of the cards
      if (mfrc522.PICC_ReadCardSerial()) {
        cardReadSuccess = true;
        Serial.println("✅ Card serial read successfully!");
      } else {
        Serial.println("❌ Read attempt " + String(readAttempts + 1) + " failed");
        readAttempts++;
        delay(100);
        
        // Reset communication
        mfrc522.PCD_Init();
        delay(50);
      }
    }
    
    if (!cardReadSuccess) {
      Serial.println("❌ Failed to read card after 3 attempts");
      Serial.println("🔧 Possible issues:");
      Serial.println("   - Card too far from reader");
      Serial.println("   - SPI communication problem");
      Serial.println("   - Card not properly positioned");
      mfrc522.PICC_HaltA();
      mfrc522.PCD_StopCrypto1();
      return;
    }
    
    // Read card ID
    String cardId = "";
    for (byte i = 0; i < mfrc522.uid.size; i++) {
      if (mfrc522.uid.uidByte[i] < 0x10) cardId += "0";
      cardId += String(mfrc522.uid.uidByte[i], HEX);
    }
    cardId.toUpperCase(); // Normalize to uppercase for consistency
    
    // Check for duplicate reads within the interval
    unsigned long currentTime = millis();
    if (cardId == lastCardId && (currentTime - lastCardRead) < CARD_READ_INTERVAL) {
      Serial.println("Duplicate card read ignored (within " + String(CARD_READ_INTERVAL/1000) + "s interval)");
      // Halt PICC even for duplicates
      mfrc522.PICC_HaltA();
      mfrc522.PCD_StopCrypto1();
      return;
    }
    
    // New card detected or enough time has passed
    lastCardId = cardId;
    lastCardRead = currentTime;
    
    // Get or create card state
    CardState* cardState = findCardState(cardId);
    if (cardState == nullptr) {
      // New card - add to tracking
      cardState = addCardState(cardId);
      Serial.println("New card added to tracking: " + cardId);
    }
    
    // Determine tap type based on card's current state
    String tapType = getNextTapType(cardId);
    
    // Update card state
    cardState->tapState = tapType;
    cardState->lastTapTime = currentTime;
    cardState->dataSent = false;
  
  // Capture GPS location at tap time
  if (currentGPS.valid) {
    cardState->lastLatitude = currentGPS.latitude;
    cardState->lastLongitude = currentGPS.longitude;
    cardState->lastLocationTimestamp = currentGPS.timestamp;
    cardState->hasLocation = true;
    Serial.println("📡 GPS Location captured for tap event:");
    Serial.println("   Latitude: " + String(currentGPS.latitude, 6));
    Serial.println("   Longitude: " + String(currentGPS.longitude, 6));
    Serial.println("   Timestamp: " + currentGPS.timestamp);
  } else {
    cardState->hasLocation = false;
    Serial.println("⚠️ GPS Location not available at tap time");
  }
  
  // Force GeoLinker to record this event even if stationary
  forceGeoLinkerEvent = cardState->hasLocation;
    
    
    // Production mode - card data is served via web server
    Serial.println("========================================");
    if (tapType == "tap_in") {
      Serial.println("🚌 PASSENGER BOARDING DETECTED!");
      Serial.println("Status: Passenger boarding - Tap In");
    } else {
      Serial.println("🚪 PASSENGER EXITING DETECTED!");
      Serial.println("Status: Passenger exiting - Tap Out");
    }
    Serial.println("Card ID: " + cardId);
    Serial.println("Card Type: Regular Passenger");
    Serial.println("Tap Type: " + tapType);
    Serial.println("Philippines Time: " + getCurrentTimestamp());
    Serial.println("========================================");
    
    // Turn on LED indicator
    digitalWrite(LED_PIN, HIGH);
    ledTurnOffTime = millis() + LED_ON_DURATION;
    Serial.println("💡 LED indicator ON");
    
    // Beep buzzer on tap in / tap out
    playTapBeep();
    
    // Halt PICC
    mfrc522.PICC_HaltA();
    mfrc522.PCD_StopCrypto1();
  }
   
   
   String getCurrentTimestamp() {
     // Get current time from NTP synchronized clock
     time_t now = time(nullptr);
     struct tm* timeinfo = localtime(&now);
     
     // Format as ISO 8601 timestamp for Philippines time (UTC+8)
     char timestamp[25];
     strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", timeinfo);
     
     // Add timezone offset for Philippines (UTC+8)
     String philippinesTime = String(timestamp) + "+08:00";
     
     return philippinesTime;
   }
   
   void printGPSInfo() {
     Serial.println("=== GPS Information ===");
     Serial.print("Latitude: ");
     Serial.println(currentGPS.latitude, 6);
     Serial.print("Longitude: ");
     Serial.println(currentGPS.longitude, 6);
     Serial.print("Speed: ");
     Serial.print(currentGPS.speed);
     Serial.println(" km/h");
     Serial.print("Course: ");
     Serial.print(currentGPS.course);
     Serial.println(" degrees");
     Serial.print("Valid: ");
     Serial.println(currentGPS.valid ? "Yes" : "No");
     Serial.println("======================");
   }
   
  
  // Web server handlers
  void handleRFIDRequest() {
   Serial.println("📱 RFID request received from Flutter app");
    
    // Add CORS headers for Flutter web compatibility
    server.sendHeader("Access-Control-Allow-Origin", "*");
    server.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
    server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
    
    // Debug: Show current RFID status
    Serial.println("🔍 RFID Status Check:");
    Serial.println("   Last Card ID: " + lastCardId);
    Serial.println("   Time since last read: " + String(millis() - lastCardRead) + "ms");
    Serial.println("   Card currently present: " + String(mfrc522.PICC_IsNewCardPresent() ? "YES" : "NO"));
    
    // Check if we have a recent card read and it hasn't been sent yet
    if (lastCardId != "" && (millis() - lastCardRead) < 10000) {
      // Find the card state
      CardState* cardState = findCardState(lastCardId);
      if (cardState != nullptr && !cardState->dataSent) {
        // Return the card data only once per tap
        DynamicJsonDocument doc(1024);
        doc["card_detected"] = true;
        doc["card_data"]["card_id"] = lastCardId;
        doc["card_data"]["card_type"] = "regular";
        doc["card_data"]["timestamp"] = getCurrentTimestamp();
        doc["card_data"]["location"] = "Bus Front Door";
        doc["card_data"]["reader_id"] = "RC522_001";
        doc["card_data"]["tap_type"] = cardState->tapState; // Use the card's tap type

        // Include GPS coordinates captured at tap time
        if (cardState->hasLocation) {
          doc["card_data"]["gps_available"] = true;
          doc["card_data"]["gps"]["latitude"] = cardState->lastLatitude;
          doc["card_data"]["gps"]["longitude"] = cardState->lastLongitude;
          doc["card_data"]["gps"]["timestamp"] = cardState->lastLocationTimestamp;
          doc["card_data"]["gps"]["source"] = "geo_linker";
        } else {
          doc["card_data"]["gps_available"] = false;
          doc["card_data"]["gps"]["message"] = "No GPS fix at tap time";
        }
        
        String jsonString;
        serializeJson(doc, jsonString);
        
        server.send(200, "application/json", jsonString);
        cardState->dataSent = true; // Mark as sent to prevent duplicate responses
        
        if (cardState->tapState == "tap_in") {
          Serial.println("✅ Sent TAP-IN data to Flutter for card " + lastCardId + ": " + jsonString);
        } else {
          Serial.println("✅ Sent TAP-OUT data to Flutter for card " + lastCardId + ": " + jsonString);
        }
      } else if (cardState != nullptr && cardState->dataSent) {
        // Card data already sent, return empty response
        DynamicJsonDocument doc(512);
        doc["card_detected"] = false;
        doc["message"] = "Card data already processed for this tap";
        
        String jsonString;
        serializeJson(doc, jsonString);
        
        server.send(200, "application/json", jsonString);
        Serial.println("Card data already sent for card " + lastCardId + ", returned empty response");
      } else {
        // Card state not found
        DynamicJsonDocument doc(512);
        doc["card_detected"] = false;
        doc["message"] = "Card state not found";
        
        String jsonString;
        serializeJson(doc, jsonString);
        
        server.send(200, "application/json", jsonString);
        Serial.println("Card state not found for card " + lastCardId);
      }
    } else {
      // No recent card read
      DynamicJsonDocument doc(512);
      doc["card_detected"] = false;
      
      String jsonString;
      serializeJson(doc, jsonString);
      
      server.send(200, "application/json", jsonString);
      Serial.println("No recent card read, sent empty response");
    }
  }
  
 void handleGPSRequest() {
   Serial.println("📡 GPS request received from Flutter app");
   
   // Add CORS headers for Flutter web compatibility
   server.sendHeader("Access-Control-Allow-Origin", "*");
   server.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
   server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
   
   // Validate GPS data before sending
   bool gpsIsValid = currentGPS.valid && 
                     currentGPS.latitude != 0.0 && 
                     currentGPS.longitude != 0.0 &&
                     currentGPS.latitude >= -90.0 && 
                     currentGPS.latitude <= 90.0 &&
                     currentGPS.longitude >= -180.0 && 
                     currentGPS.longitude <= 180.0;
   
   if (gpsIsValid) {
     DynamicJsonDocument doc(1024);
     doc["gps_available"] = true;
     doc["gps_data"]["latitude"] = currentGPS.latitude;
     doc["gps_data"]["longitude"] = currentGPS.longitude;
     doc["gps_data"]["speed"] = currentGPS.speed;
     doc["gps_data"]["heading"] = currentGPS.course;
     doc["gps_data"]["accuracy"] = 5.0; // Default accuracy
     doc["gps_data"]["satellites"] = gps.satellites.value();
     doc["gps_data"]["timestamp"] = getCurrentTimestamp();
     doc["gps_data"]["device_id"] = "ESP32_001";
     
     String jsonString;
     serializeJson(doc, jsonString);
     
     server.send(200, "application/json", jsonString);
     Serial.println("✅ Sent GPS data to Flutter for GeoLinker");
     Serial.println("   Lat: " + String(currentGPS.latitude, 6) + ", Lng: " + String(currentGPS.longitude, 6));
     Serial.println("   Satellites: " + String(gps.satellites.value()));
   } else {
     DynamicJsonDocument doc(512);
     doc["gps_available"] = false;
     
     // Provide detailed status information
     String statusMsg = "No GPS fix available";
     if (!gps.location.isValid()) {
       statusMsg = "Waiting for satellite fix (" + String(gps.satellites.value()) + " satellites)";
     } else if (currentGPS.latitude == 0.0 || currentGPS.longitude == 0.0) {
       statusMsg = "Invalid coordinates (0.0, 0.0) - waiting for valid fix";
     }
     
     doc["message"] = statusMsg;
     doc["satellites"] = gps.satellites.value();
     doc["location_valid"] = gps.location.isValid();
     doc["date_valid"] = gps.date.isValid();
     doc["time_valid"] = gps.time.isValid();
     
     String jsonString;
     serializeJson(doc, jsonString);
     
     server.send(200, "application/json", jsonString);
     Serial.println("⚠️ No valid GPS fix, sent status response");
     Serial.println("   Satellites: " + String(gps.satellites.value()));
     Serial.println("   Location Valid: " + String(gps.location.isValid() ? "Yes" : "No"));
   }
 }
 

// Send GPS location to GeoLinker for tracking
// GeoLinker will create waypoints for each location update (expected behavior)
uint8_t sendLocationToGeoLinker() {
  if (!currentGPS.valid || !gps.location.isValid()) {
    return STATUS_GPS_ERROR;
  }
  
  if (WiFi.status() != WL_CONNECTED) {
    return STATUS_NETWORK_ERROR;
  }
  
  // Check available memory before SSL operations (SSL is memory-intensive)
  #ifdef ESP32
    size_t freeHeap = ESP.getFreeHeap();
    Serial.print("   Free heap memory: ");
    Serial.print(freeHeap);
    Serial.println(" bytes");
    if (freeHeap < 20000) {
      Serial.println("   ⚠️ Low memory warning - SSL may fail");
    }
  #endif
  
  HTTPClient http;
  WiFiClientSecure client;
  
  // Configure SSL/TLS for ESP32 - Enhanced configuration for better reliability
  // ESP32 needs proper SSL configuration for HTTPS connections
  // Important: setInsecure() must be called before http.begin()
  client.setInsecure(); // Skip certificate validation (required for ESP32)
  
  // Set timeouts for SSL handshake and connection - Increased for reliability
  client.setTimeout(30); // 30 second timeout for SSL operations
  
  Serial.println("   Configuring HTTPS connection...");
  Serial.println("   Target: https://www.circuitdigest.cloud/api/v1/geolinker");
  Serial.print("   WiFi Status: ");
  Serial.println(WiFi.status() == WL_CONNECTED ? "Connected" : "Disconnected");
  if (WiFi.status() == WL_CONNECTED) {
    Serial.print("   IP Address: ");
    Serial.println(WiFi.localIP());
    Serial.print("   Signal Strength: ");
    Serial.print(WiFi.RSSI());
    Serial.println(" dBm");
  }
  
  // First, verify internet connectivity
  Serial.println("   Checking internet connectivity...");
  Serial.print("   Gateway IP: ");
  Serial.println(WiFi.gatewayIP());
  Serial.print("   Subnet Mask: ");
  Serial.println(WiFi.subnetMask());
  Serial.print("   DNS Server: ");
  IPAddress currentDNS = WiFi.dnsIP();
  Serial.println(currentDNS);
  
  Serial.println("   Testing DNS resolution...");
  IPAddress serverIP;
  bool dnsResolved = false;
  int dnsAttempts = 0;
  const int maxDnsAttempts = 3;
  
  while (!dnsResolved && dnsAttempts < maxDnsAttempts) {
    dnsResolved = WiFi.hostByName("www.circuitdigest.cloud", serverIP);
    if (dnsResolved && serverIP != IPAddress(0, 0, 0, 0)) {
      Serial.print("   ✅ DNS resolved: ");
      Serial.println(serverIP);
      break;
    } else {
      dnsAttempts++;
      Serial.print("   ⚠️ DNS resolution attempt ");
      Serial.print(dnsAttempts);
      Serial.print(" failed");
      if (serverIP == IPAddress(0, 0, 0, 0)) {
        Serial.println(" (returned 0.0.0.0)");
      } else {
        Serial.print(" (got: ");
        Serial.print(serverIP);
        Serial.println(")");
      }
      if (dnsAttempts < maxDnsAttempts) {
        delay(2000); // Wait 2 seconds before retry
      }
    }
  }
  
  // If DNS failed, try setting Google DNS explicitly
  if (!dnsResolved || serverIP == IPAddress(0, 0, 0, 0)) {
    Serial.println("   ❌ DNS resolution failed!");
    Serial.println("   Diagnosing network issue...");
    
    // Check if we have a valid gateway (indicates router connection)
    if (WiFi.gatewayIP() == IPAddress(0, 0, 0, 0)) {
      Serial.println("   ❌ No gateway IP - WiFi may not have internet access");
      Serial.println("   Check if your WiFi network has internet connectivity");
      return STATUS_NETWORK_ERROR;
    }
    
    // Try setting Google DNS explicitly if not already set
    if (currentDNS != IPAddress(8, 8, 8, 8) && currentDNS != IPAddress(8, 8, 4, 4)) {
      Serial.println("   Setting Google DNS (8.8.8.8) as fallback...");
      WiFi.config(WiFi.localIP(), WiFi.gatewayIP(), IPAddress(8, 8, 8, 8), WiFi.subnetMask());
      delay(3000); // Wait longer for DNS to be set
      
      // Try DNS resolution again with Google DNS
      Serial.println("   Retrying DNS resolution with Google DNS...");
      dnsResolved = WiFi.hostByName("api.circuitdigest.cloud", serverIP);
      if (dnsResolved && serverIP != IPAddress(0, 0, 0, 0)) {
        Serial.print("   ✅ DNS resolved with Google DNS: ");
        Serial.println(serverIP);
      } else {
        Serial.println("   ❌ DNS resolution still failed");
      }
    } else {
      Serial.println("   ⚠️ Already using Google DNS, but resolution still failing");
    }
    
    // If still failing, try resolving www.circuitdigest.cloud (main domain)
    if (!dnsResolved || serverIP == IPAddress(0, 0, 0, 0)) {
      Serial.println("   Trying to resolve www.circuitdigest.cloud (main domain)...");
      IPAddress wwwIP;
      bool wwwResolved = WiFi.hostByName("www.circuitdigest.cloud", wwwIP);
      if (wwwResolved && wwwIP != IPAddress(0, 0, 0, 0)) {
        Serial.print("   ✅ www.circuitdigest.cloud resolved: ");
        Serial.println(wwwIP);
        Serial.println("   ⚠️ api.circuitdigest.cloud subdomain may not exist");
        Serial.println("   Trying to use www.circuitdigest.cloud for API...");
        // Use www domain instead - API might be on same server
        serverIP = wwwIP;
        dnsResolved = true;
      } else {
        Serial.println("   ⚠️ www.circuitdigest.cloud also failed");
        
        // Test with google.com to verify DNS works at all
        Serial.println("   Testing DNS with google.com...");
        IPAddress googleIP;
        bool googleDnsWorks = WiFi.hostByName("google.com", googleIP);
        if (googleDnsWorks && googleIP != IPAddress(0, 0, 0, 0)) {
          Serial.print("   ✅ Google DNS works (resolved: ");
          Serial.print(googleIP);
          Serial.println(")");
          Serial.println("   ⚠️ Circuit Digest domains not resolving - may be blocked or down");
        } else {
          Serial.println("   ❌ Even google.com DNS fails - no internet connectivity!");
          Serial.println("   Your WiFi network may not have internet access");
          Serial.println("   Check:");
          Serial.println("   - Router is connected to internet");
          Serial.println("   - No firewall blocking DNS");
          Serial.println("   - WiFi network allows internet access");
          return STATUS_NETWORK_ERROR;
        }
      }
    }
    
    // Final check - if still no resolution, abort
    if (!dnsResolved || serverIP == IPAddress(0, 0, 0, 0)) {
      Serial.println("   ❌ Cannot resolve www.circuitdigest.cloud");
      Serial.println("   ⚠️ Note: Some networks block certain domains");
      Serial.println("   Try:");
      Serial.println("   1. Check if domain exists: https://www.circuitdigest.cloud");
      Serial.println("   2. Try from a computer/phone on same network");
      Serial.println("   3. Check router firewall settings");
      Serial.println("   4. Verify internet connectivity");
      return STATUS_NETWORK_ERROR;
    }
  }
  
  Serial.println("   Initializing HTTPS connection...");
  Serial.print("   Connecting to: ");
  Serial.println(GEO_LINKER_API_URL);
  bool httpBeginResult = http.begin(client, GEO_LINKER_API_URL);
  if (!httpBeginResult) {
    Serial.println("❌ GeoLinker: Failed to begin HTTP connection!");
    Serial.println("   Check WiFi connection and DNS resolution");
    return STATUS_NETWORK_ERROR;
  }
  
  http.addHeader("Content-Type", "application/json");
  
  http.addHeader("Authorization", String(geoLinkerApiKey));
  Serial.print("   Authorization header: ");
  Serial.println(String(geoLinkerApiKey).substring(0, 4) + "****");
  Serial.println("   ⚠️ If you get 401 error, verify API key in CircuitDigest account");
  
  // Set timeouts - increased significantly for SSL handshake
  http.setTimeout(30000); // 30 second timeout (increased for SSL handshake)
  http.setConnectTimeout(15000); // 15 second connection timeout
  Serial.println("   Timeout set to 30 seconds (connection: 15s)");
  
  // Timestamp format matches Circuit Digest GeoLinker API: "YYYY-MM-DD HH:MM:SS"
  struct tm timeinfo;
  if (!getLocalTime(&timeinfo)) {
    time_t now = time(nullptr);
    struct tm* g = gmtime(&now);
    if (g == nullptr) {
      Serial.println("   ❌ GeoLinker: no valid clock (NTP?) for timestamp");
      return STATUS_PARSE_ERROR;
    }
    timeinfo = *g;
  }
  char timestamp[24];
  strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", &timeinfo);
  String timestampStr = String(timestamp);

  DynamicJsonDocument doc(1024);
  doc["device_id"] = geoLinkerDeviceId;
  JsonArray tsArr = doc.createNestedArray("timestamp");
  tsArr.add(timestampStr);
  JsonArray latArr = doc.createNestedArray("lat");
  latArr.add(currentGPS.latitude);
  JsonArray longArr = doc.createNestedArray("long");
  longArr.add(currentGPS.longitude);
  JsonArray payloadArr = doc.createNestedArray("payload");
  JsonObject payloadObj = payloadArr.createNestedObject();
  if (currentGPS.speed >= 0) {
    payloadObj["speed"] = currentGPS.speed;
  }
  if (currentGPS.course >= 0) {
    payloadObj["heading"] = currentGPS.course;
  }
  payloadObj["accuracy"] = 5.0;
  payloadObj["source"] = "esp32";
  payloadObj["mode"] = "realtime";
  
  String jsonString;
  serializeJson(doc, jsonString);
  
  // Debug: Print the JSON payload being sent
  Serial.println("📤 GeoLinker: Sending location data...");
  Serial.println("   Device ID: " + String(geoLinkerDeviceId));
  Serial.println("   API Key: " + String(geoLinkerApiKey).substring(0, 4) + "****"); // Show only first 4 chars for security
  Serial.println("   Payload: " + jsonString);
  
  Serial.println("   Sending HTTP POST request...");
  
  // Try the request with retry logic for network errors
  // Use exponential backoff for retries
  int httpResponseCode = -1;
  int retryCount = 0;
  const int maxRetries = 3;
  
  while (httpResponseCode < 0 && retryCount < maxRetries) {
    if (retryCount > 0) {
      Serial.print("   ⚠️ Retry attempt ");
      Serial.print(retryCount);
      Serial.print(" of ");
      Serial.println(maxRetries - 1);
      
      // Close previous connection completely
      Serial.println("   Closing previous connection...");
      http.end();
      client.stop();
      delay(1000); // Wait before retry
      
      // Exponential backoff: 2s, 4s, 8s
      int backoffDelay = 2000 * retryCount;
      Serial.print("   Waiting ");
      Serial.print(backoffDelay / 1000);
      Serial.println(" seconds before retry...");
      delay(backoffDelay);
      
      // Reinitialize connection with completely fresh client
      Serial.println("   Reinitializing connection with fresh SSL client...");
      
      // Create a completely new client for retry
      WiFiClientSecure retryClient;
      retryClient.setInsecure();
      retryClient.setTimeout(30);
      
      // Re-resolve DNS with retry logic
      IPAddress retryServerIP;
      bool retryDnsResolved = false;
      int retryDnsAttempts = 0;
      
      while (!retryDnsResolved && retryDnsAttempts < 3) {
        retryDnsResolved = WiFi.hostByName("www.circuitdigest.cloud", retryServerIP);
        if (retryDnsResolved && retryServerIP != IPAddress(0, 0, 0, 0)) {
          Serial.print("   ✅ DNS resolved: ");
          Serial.println(retryServerIP);
          break;
        } else {
          retryDnsAttempts++;
          if (retryDnsAttempts < 3) {
            delay(1000);
          }
        }
      }
      
      if (!retryDnsResolved || retryServerIP == IPAddress(0, 0, 0, 0)) {
        Serial.println("   ❌ DNS resolution failed during retry - skipping this attempt");
        retryCount++;
        continue;
      }

      bool httpBeginResult = http.begin(retryClient, GEO_LINKER_API_URL);
      if (!httpBeginResult) {
        Serial.println("   ❌ Failed to reinitialize connection");
        retryCount++;
        continue;
      }
      
      http.addHeader("Content-Type", "application/json");
      http.addHeader("Authorization", String(geoLinkerApiKey));
      http.setTimeout(30000);
      http.setConnectTimeout(15000);
    }
    
    Serial.print("   Attempt ");
    Serial.print(retryCount + 1);
    Serial.print(": Sending POST (this may take 10-30 seconds for SSL handshake)...");
    
    // Give more time for SSL handshake
    unsigned long startTime = millis();
    httpResponseCode = http.POST(jsonString);
    unsigned long elapsed = millis() - startTime;
    
    Serial.print(" Response: ");
    Serial.print(httpResponseCode);
    Serial.print(" (took ");
    Serial.print(elapsed / 1000);
    Serial.println(" seconds)");
    
    retryCount++;
  }
  
  uint8_t status = 0;
  
  Serial.print("   HTTP Response Code: ");
  Serial.println(httpResponseCode);
  
  // Get response body for debugging
  String responseBody = http.getString();
  Serial.print("   Response Body: ");
  Serial.println(responseBody.length() > 0 ? responseBody : "(empty)");
  
  if (httpResponseCode == 200 || httpResponseCode == 201) {
    status = STATUS_SENT;
    Serial.println("✅ GeoLinker: Location sent successfully!");
    Serial.print("   Location: ");
    Serial.print(currentGPS.latitude, 6);
    Serial.print(", ");
    Serial.println(currentGPS.longitude, 6);
    Serial.println("   ✅ Device 'GoFare_tracker' should now be visible in GeoLinker");
    Serial.println("   🌐 View at: https://www.circuitdigest.cloud/geolinker?device_id=" + String(geoLinkerDeviceId));
    if (responseBody.length() > 0) {
      Serial.println("   Response: " + responseBody);
    }
  } else if (httpResponseCode == 400) {
    status = STATUS_BAD_REQUEST_ERROR;
    Serial.print("❌ GeoLinker: Bad request (Code: ");
    Serial.print(httpResponseCode);
    Serial.println(") - Check API key and data format");
    Serial.println("   Response: " + responseBody);
    Serial.println("   Payload sent: " + jsonString);
  } else if (httpResponseCode == 401) {
    status = STATUS_BAD_REQUEST_ERROR;
    Serial.println("❌ GeoLinker: Unauthorized (401) - Invalid API key!");
    Serial.println("   Current API Key: " + String(geoLinkerApiKey).substring(0, 4) + "****");
    Serial.println("   Response: " + responseBody);
    Serial.println("   🔧 Troubleshooting steps:");
    Serial.println("   1. Log in to https://www.circuitdigest.cloud");
    Serial.println("   2. Go to 'My Account' → Generate API Key");
    Serial.println("   3. Copy the NEW API key");
    Serial.println("   4. Update geoLinkerApiKey in ESP32 code (line 64)");
    Serial.println("   5. Check if API key has expired or reached limit (10,000 data points)");
    Serial.println("   6. Verify API key matches Flutter app config");
  } else if (httpResponseCode == 429) {
    status = STATUS_NETWORK_ERROR;
    Serial.println("⚠️ GeoLinker: Rate limited (HTTP 429) - Too many requests");
    Serial.println("   Response: " + responseBody);
  } else if (httpResponseCode == 500) {
    status = STATUS_INTERNAL_SERVER_ERROR;
    Serial.println("❌ GeoLinker: Server error (HTTP 500)");
    Serial.println("   Response: " + responseBody);
  } else if (httpResponseCode < 0) {
    status = STATUS_NETWORK_ERROR;
    Serial.print("❌ GeoLinker: Network error (Code: ");
    Serial.print(httpResponseCode);
    Serial.println(")");
    
    // Detailed error diagnosis
    Serial.println("   🔍 Diagnosing connection issue...");
    Serial.print("   WiFi Status: ");
    Serial.println(WiFi.status() == WL_CONNECTED ? "✅ Connected" : "❌ Disconnected");
    if (WiFi.status() == WL_CONNECTED) {
      Serial.print("   IP Address: ");
      Serial.println(WiFi.localIP());
      Serial.print("   Signal Strength: ");
      Serial.print(WiFi.RSSI());
      Serial.println(" dBm");
    }
    
    Serial.println("   Common causes for error -1:");
    Serial.println("   - SSL/TLS handshake failure");
    Serial.println("   - DNS resolution failure");
    Serial.println("   - Firewall blocking HTTPS");
    Serial.println("   - Server unreachable");
    Serial.println("   - Insufficient memory for SSL");
    
    // Try to test basic connectivity
    Serial.println("   Testing DNS resolution...");
    IPAddress serverIP;
    if (WiFi.hostByName("api.circuitdigest.cloud", serverIP)) {
      Serial.print("   ✅ DNS resolved: ");
      Serial.println(serverIP);
    } else {
      Serial.println("   ❌ DNS resolution failed!");
    }
  } else {
    status = STATUS_NETWORK_ERROR;
    Serial.print("⚠️ GeoLinker: Unexpected response (Code: ");
    Serial.print(httpResponseCode);
    Serial.println(")");
    Serial.println("   Response: " + responseBody);
  }
  
  // Clean up connection properly
  http.end();
  client.stop();
  
  // Small delay to ensure cleanup completes
  delay(100);
  
  return status;
}
 