# GeoLinker WebView Implementation Guide

## 🗺️ **Overview**

This implementation provides a comprehensive WebView-based map solution using GeoLinker integration with real-time user location tracking for your Go Fare transportation app.

## 📁 **Files Created**

### **Core Components**
- `lib/core/features/maps/presentation/widgets/geolinker_webview.dart` - WebView widget for GeoLinker
- `lib/core/features/maps/presentation/pages/map_view_page.dart` - Main MapView page with user tracking
- `lib/core/features/maps/domain/services/location_service.dart` - Abstract location service interface
- `lib/core/features/maps/data/services/supabase_location_service.dart` - Supabase implementation
- `LOCATION_TRACKING_SCHEMA.sql` - Database schema for location tracking

### **Updated Files**
- `lib/core/features/home/presentation/pages/home_page.dart` - Added MapView navigation
- `lib/core/features/auth/presentation/pages/admin_home_page.dart` - Added MapView navigation
- `lib/core/features/auth/presentation/pages/operator_home_page.dart` - Added MapView navigation

## 🚀 **Setup Instructions**

### **1. Database Setup**
Run the SQL script in your Supabase SQL Editor:

```sql
-- Copy and run LOCATION_TRACKING_SCHEMA.sql
-- This creates user_locations and location_history tables
-- Sets up Row Level Security policies
-- Creates necessary indexes for performance
```

### **2. Dependencies**
The required dependencies are already in your `pubspec.yaml`:
- `webview_flutter: ^4.4.2`
- `geolocator: ^10.1.0`
- `permission_handler: ^11.0.1`

### **3. Permissions**
Add these permissions to your `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```

## 🎯 **Features Implemented**

### **GeoLinker WebView Widget**
- ✅ Custom WebView with navigation controls
- ✅ Error handling and retry functionality
- ✅ Loading indicators
- ✅ JavaScript support for interactive maps
- ✅ Location services integration

### **MapView Page**
- ✅ Real-time location tracking
- ✅ Permission handling
- ✅ Start/stop tracking functionality
- ✅ Display all users' locations
- ✅ Location info panel
- ✅ Error handling with retry options

### **Location Services**
- ✅ Current location retrieval
- ✅ Location tracking start/stop
- ✅ All users' locations retrieval
- ✅ Location history tracking
- ✅ Supabase integration

### **Database Integration**
- ✅ User locations table
- ✅ Location history table
- ✅ Row Level Security policies
- ✅ Performance indexes
- ✅ Automatic timestamp updates

## 🔧 **Usage**

### **Accessing MapView**
1. **Passenger**: Tap "Map View" tile on home page
2. **Admin**: Tap "Map View" tile on admin dashboard
3. **Operator**: Tap "Map View" tile on operator dashboard

### **Location Tracking**
1. **Start Tracking**: Tap the location icon in the app bar
2. **Stop Tracking**: Tap the location-off icon in the app bar
3. **Refresh Users**: Tap the refresh icon to update user locations

### **Map Features**
- **Navigation**: Use back/forward buttons in app bar
- **Reload**: Tap refresh button to reload the map
- **Current Location**: Tap the floating action button to center on your location

## 🗺️ **GeoLinker Integration**

### **Default Map**
- Uses Google Maps as the default GeoLinker provider
- Displays current user's location
- Shows all tracked users as markers

### **Customization**
You can customize the GeoLinker URL in `geolinker_webview.dart`:

```dart
void _loadDefaultGeoLinkerUrl() {
  // Change this to your preferred GeoLinker service
  const defaultUrl = 'https://your-geolinker-service.com/maps';
  _loadUrl(defaultUrl);
}
```

### **URL Parameters**
The system automatically adds:
- Current location coordinates
- User markers for all tracked users
- Zoom level and map type

## 📊 **Database Schema**

### **user_locations Table**
- `user_id`: Reference to auth.users
- `latitude`: Current latitude
- `longitude`: Current longitude
- `is_tracking`: Whether user is actively tracking
- `last_updated`: Last location update timestamp

### **location_history Table**
- `user_id`: Reference to auth.users
- `latitude`: Historical latitude
- `longitude`: Historical longitude
- `timestamp`: When location was recorded
- `accuracy`, `speed`, `heading`: Additional location data

## 🔒 **Security**

### **Row Level Security (RLS)**
- Users can view all locations (for map display)
- Users can only update their own location
- Users can only insert their own location history

### **Permissions**
- Location permissions are requested at runtime
- Graceful handling of denied permissions
- Clear error messages for permission issues

## 🎨 **UI/UX Features**

### **Location Info Panel**
- Current coordinates display
- Number of users online
- Tracking status indicator
- Real-time updates

### **Error Handling**
- Permission denied scenarios
- Network connectivity issues
- Location service errors
- Retry mechanisms

### **Loading States**
- Loading indicators during location requests
- Progress feedback for map loading
- Smooth transitions between states

## 🔄 **Real-time Updates**

### **Location Tracking**
- Automatic location updates when tracking is enabled
- Background location updates (when app is active)
- Location history logging for analytics

### **User Display**
- Real-time user count updates
- Live location markers on map
- Automatic refresh capabilities

## 🚀 **Next Steps**

### **Potential Enhancements**
1. **Background Location Tracking**: Implement background location updates
2. **Route Tracking**: Add route history and path visualization
3. **Geofencing**: Add location-based notifications
4. **Offline Maps**: Cache map data for offline usage
5. **Custom Markers**: Add custom icons for different user types
6. **Heat Maps**: Show user density in different areas

### **Performance Optimizations**
1. **Location Throttling**: Limit location update frequency
2. **Data Compression**: Optimize location data storage
3. **Caching**: Cache frequently accessed location data
4. **Batch Updates**: Group location updates for efficiency

## 🐛 **Troubleshooting**

### **Common Issues**
1. **Location Permission Denied**: Check device settings and app permissions
2. **Map Not Loading**: Verify internet connection and WebView permissions
3. **Users Not Showing**: Check RLS policies and database permissions
4. **Tracking Not Working**: Verify location services are enabled

### **Debug Tools**
- Console logs for location updates
- Database query logging
- WebView error handling
- Permission status checking

## 📱 **Testing**

### **Test Scenarios**
1. **Permission Flow**: Test permission request and denial scenarios
2. **Location Tracking**: Test start/stop tracking functionality
3. **Map Display**: Test map loading and navigation
4. **User Display**: Test multiple users showing on map
5. **Error Handling**: Test network and permission error scenarios

Your GeoLinker WebView implementation is now complete and ready for use! 🎉
