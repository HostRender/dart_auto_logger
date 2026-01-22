# Human Log Parsing Guide

Algorithm for analyzing debug logs produced by `dart_auto_logger` package (pure Dart) or `auto_logger` package (Flutter).

---

## 1. Log Format

```
[45.2s] [LEVEL] [SESSION] [CID] [COMPONENT] [EVENT] | MESSAGE | {METADATA}
```

| Field | Description | Example |
|-------|-------------|---------|
| TIME | Seconds since session start | `45.2s` |
| LEVEL | DEBUG, INFO, WARN, ERROR, FATAL | `ERROR` |
| SESSION | 8-char session ID | `A1B2C3D4` |
| CID | Correlation ID (or `-` if none) | `CID-12345678` |
| COMPONENT | HTTP, UI, STATE, NAV, FILE, PLATFORM, LIFECYCLE, TIMER, MEMORY, APP, FUNCTION | `HTTP` |
| EVENT | Specific event type | `HTTP_COMPLETE` |
| MESSAGE | Human-readable message | `GET /users → 200` |
| METADATA | JSON object with details | `{"duration_ms": 150}` |

---

## 2. Problem Markers (Search First)

```
⚠️PROBLEM  - Error with context (search: "PROBLEM")
🔴CRASH    - Fatal crash (search: "CRASH")
⏰TIMEOUT  - Operation timeout (search: "TIMEOUT")
❌STUCK    - Operation stuck/hung (search: "STUCK")
```

**Note:** 🔒LEAK and 🥶FREEZE markers are Flutter-only (use `auto_logger` package for Flutter apps).

**Quick scan:** `grep -E "PROBLEM|CRASH|TIMEOUT|STUCK" logs.txt`

**All problem types include full debugging context:**
- `sourceLocation` - File:line where the problem was logged (e.g., `home_screen.dart:45`)
- `triggerAction` - The user action that triggered the problem
- `userTrail` - Last user actions before the problem (max configurable via `autoLoggerConfig.userTrailMaxItems`, default: 100)
- `trailHash` - Hash of user flow for deduplication
- `pendingOps` - Loading operations in progress
- `pendingHttp` - HTTP requests in flight
- `routeStack` - Current navigation stack
- `state` - App state snapshot (if configured)
- `files` - Source files from stack trace (for crashes/errors)

**Note:** Frame drop/shader jank analysis is Flutter-only (use `auto_logger` package).

---

## 2.1 Error Deduplication (Fingerprints + Trail Hash)

Each error includes two hashes:
- `fingerprint` = hash of error type + location (same bug)
- `trailHash` = hash of user actions before error (same flow)

**Deduplication logic:**

| fingerprint | trailHash | Meaning |
|-------------|-----------|---------|
| Same | Same | Exact duplicate → skip |
| Same | Different | Same bug, different trigger → note both flows |
| Different | Any | Different bug → separate issue |

```bash
# Find unique errors
grep "CRASH\|PROBLEM\|TIMEOUT\|STUCK" logs.txt | jq -s 'group_by(.fingerprint)'

# Find same bug with different triggers
grep "fingerprint\":\"ABC12345" logs.txt | jq -s 'group_by(.trailHash)'
```

**Example:**
```
Fingerprint ABC12345:
  - trailHash 11111111: Login → Profile → CRASH (3 times)
  - trailHash 22222222: Settings → Profile → CRASH (1 time)
  
→ Same bug, 2 different ways to trigger it
```

---

## 3. Analysis Algorithm

### Step 1: Session Identification
```bash
# Find all sessions
grep -oE '\[[A-Z0-9]{8}\]' logs.txt | sort -u

# Filter to specific session
grep '\[A1B2C3D4\]' logs.txt > session.txt
```

### Step 2: Find Problems
```bash
# All problems in chronological order
grep -E "PROBLEM|CRASH|TIMEOUT|STUCK" session.txt
```

### Step 3: Trace Correlation ID
```bash
# Find all events for a specific operation
grep 'CID-12345678' session.txt
```

### Step 4: Component Analysis
```bash
# HTTP issues
grep '\[HTTP\]' session.txt | grep -E "ERROR|FAILED"

# UI issues
grep '\[UI\]' session.txt | grep -E "FRAME_DROP|FREEZE|SHADER"

# Memory issues
grep '\[MEMORY\]' session.txt

# State issues
grep '\[STATE\]' session.txt | grep ERROR
```

---

## 4. Common Patterns

### 4.1 HTTP Request Flow
```
[HTTP_START]     → Request initiated, CID assigned
[HTTP_COMPLETE]  → Success with status code
[HTTP_ERROR]     → ⚠️PROBLEM HTTP error
```

**Healthy pattern:**
```
HTTP_START → HTTP_COMPLETE (ms < 3000)
```

**Problem patterns:**
- `HTTP_START` without `HTTP_COMPLETE` = Request hung
- `HTTP_COMPLETE` with status 4xx/5xx = Server error
- `HTTP_ERROR` = Network/connection issue
- High `ms` = Slow response

### 4.1.1 gRPC Flow (if using gRPC)
```
[GRPC_START]     → gRPC call initiated
[GRPC_COMPLETE]  → gRPC call success
[GRPC_ERROR]     → ⚠️PROBLEM gRPC error
```

**Note:** gRPC uses HTTP/2, not captured by HttpOverrides. Use `grpcLogger.call()` wrapper.

### 4.1.2 WebSocket Flow
```
[WS_CONNECT_START] → WebSocket connecting
[WS_CONNECTED]     → WebSocket connected
[WS_SEND]          → Message sent
[WS_RECEIVE]       → Message received
[WS_CLOSE]         → WebSocket closed
[WS_CONNECT_FAILED]→ ⚠️PROBLEM Connection failed
[WS_SEND_ERROR]    → ⚠️PROBLEM Send error
```

**Note:** Use `LoggingWebSocketChannel.connect()` instead of `WebSocketChannel.connect()` for automatic logging on all platforms.

### 4.2 Navigation Flow
```
[PUSH]        → Screen pushed
[POP]         → Screen popped
[REPLACE]     → Screen replaced
[REMOVE]      → Screen removed
[SWIPE_START] → Back gesture started
[SWIPE_END]   → Back gesture ended
[ROUTE_NOT_FOUND] → ⚠️PROBLEM 404
[SYSTEM_PUSH] → Deep link received
[SYSTEM_POP]  → System back button
```

**Check for:**
- `ROUTE_NOT_FOUND` = Invalid navigation attempt
- Rapid PUSH/POP = Possible navigation bug
- Missing POP = Screen not properly dismissed

### 4.3 Performance Issues
```
[SLOW_STARTUP]      → App startup > 30s (⚠️PROBLEM, configurable via AutoLogger.slowStartupThreshold) [Flutter only]
[FRAME_SLOW]        → Frame > 16ms [Flutter only]
[FRAME_DROP]        → Frame > 700ms (⚠️PROBLEM, configurable via performanceMonitor.frameDropThresholdMs) [Flutter only]
[FRAME_SEVERE_DROP] → Frame > 3000ms (⚠️PROBLEM, configurable via performanceMonitor.severeFrameDropThresholdMs) [Flutter only]
[SHADER_JANK]       → Shader compilation > 700ms (⚠️PROBLEM, configurable via performanceMonitor.shaderJankThresholdMs) [Flutter only]
[UI_FREEZE]         → No frames > 5000ms when active (🥶FREEZE, configurable via performanceMonitor.freezeThresholdMs) [Flutter only]
[SLOW_CALLBACK]     → Callback > 2000ms (⚠️PROBLEM, configurable via autoLoggerConfig.slowCallbackThresholdMs)
```

**Note:** Frame drop, shader jank, UI freeze, and memory leak detection are Flutter-only features. Use `auto_logger` package for Flutter apps.

### 4.4 Memory Issues [Flutter only]

Memory leak detection (🔒LEAK) and memory pressure monitoring are Flutter-only features provided by the `auto_logger` package.

### 4.5 Platform Views [Flutter only]

Platform view logging is Flutter-only. Use `auto_logger` package for Flutter apps.

### 4.5.1 Platform Channels [Flutter only]

Platform channel logging is Flutter-only. Use `auto_logger` package for Flutter apps.

**Covers ALL plugins automatically:** SharedPreferences, flutter_secure_storage, camera, geolocator, image_picker, permission_handler, local_auth, connectivity_plus, battery_plus, and any other plugin using MethodChannel or EventChannel.

**Check for:**
- Failed plugin calls (missing method handlers)
- Slow native operations
- Plugin communication patterns

### 4.6 State Management
```
[BLOC_CREATE]    → BLoC created
[BLOC_EVENT]     → Event dispatched
[BLOC_CHANGE]    → State changed (Cubit)
[BLOC_TRANSITION]→ State transition (Bloc with event)
[BLOC_ERROR]     → ⚠️PROBLEM BLoC error
[BLOC_CLOSE]     → BLoC closed
[PROVIDER_ADD]   → Riverpod provider added
[PROVIDER_UPDATE]→ Riverpod provider updated
[PROVIDER_DISPOSE]→ Riverpod provider disposed
[PROVIDER_FAIL]  → ⚠️PROBLEM Riverpod provider error
```

**Check for:**
- BLOC_ERROR = Exception in BLoC
- CREATE without CLOSE = Potential leak
- Rapid CHANGE/TRANSITION events = Possible infinite loop

### 4.7 Lifecycle
```
[LIFECYCLE]     → paused/resumed/inactive/detached
[BRIGHTNESS]    → Dark/light mode change
[LOCALES]       → Language change
[TEXT_SCALE]    → Accessibility text size
[METRICS]       → Screen size/rotation
[SYSTEM_POP]    → Android back button
[SYSTEM_PUSH]   → Deep link received
```

### 4.8 File Operations
```
[FILE_READ]     → File read
[FILE_WRITE]    → File write
[FILE_DELETE]   → File deleted
[FILE_COPY]     → File copied
[DIR_LIST]      → Directory listed
[ASSET_LOAD_START]    → Asset loading started
[ASSET_LOAD_COMPLETE] → Asset loaded
[SQL_SELECT_START]      → SELECT query started
[SQL_SELECT_COMPLETE]   → SELECT completed (includes row count)
[SQL_INSERT_START]      → INSERT query started
[SQL_INSERT_COMPLETE]   → INSERT completed (includes insert ID)
[SQL_UPDATE_START]      → UPDATE query started
[SQL_UPDATE_COMPLETE]   → UPDATE completed (includes rows affected)
[SQL_DELETE_START]      → DELETE query started
[SQL_DELETE_COMPLETE]   → DELETE completed (includes rows affected)
[SQL_CUSTOM_START]      → Custom SQL started
[SQL_CUSTOM_COMPLETE]   → Custom SQL completed
[SQL_BATCH_START]       → Batch operation started
[SQL_BATCH_COMPLETE]    → Batch completed
[SQL_BATCH_ERROR]       → ⚠️PROBLEM Batch failed
[SQL_TRANSACTION_BEGIN] → Transaction started
[SQL_TRANSACTION_COMMIT]→ Transaction committed
[SQL_TRANSACTION_ROLLBACK]→ Transaction rolled back
[SQL_TRANSACTION_ERROR] → ⚠️PROBLEM Transaction failed
[SQL_ERROR]             → ⚠️PROBLEM Query failed (includes full context)
```

---

## 5. Debugging Workflows

### 5.1 "App Crashed" Report
```bash
# 1. Find crash
grep "CRASH" logs.txt

# 2. Get correlation ID from crash
# Example: CID-12345678

# 3. Trace full operation
grep "CID-12345678" logs.txt

# 4. Get user trail before crash
grep -B50 "CRASH" logs.txt | grep -E "TAP|NAV_PUSH|KEYBOARD"
```

### 5.2 "App is Slow" Report
```bash
# 1. Find performance issues
grep -E "FRAME_DROP|FREEZE|SLOW_CALLBACK" logs.txt

# 2. Check HTTP timing
grep "HTTP_COMPLETE" logs.txt | grep -E '"ms":[0-9]{4,}'

# 3. Check for shader jank
grep "SHADER_JANK" logs.txt
```

### 5.3 "Feature Doesn't Work" Report
```bash
# 1. Find relevant component
grep '\[STATE\]' logs.txt  # or HTTP, NAV, etc.

# 2. Look for errors
grep -E "ERROR|FAILED|PROBLEM" logs.txt

# 3. Check API responses
grep "HTTP_COMPLETE\|HTTP_ERROR" logs.txt
```

### 5.4 "Memory Issues" Report [Flutter only]

Memory leak detection is Flutter-only. Use `auto_logger` package for Flutter apps.

---

## 6. Metadata Fields Reference

### HTTP Metadata
```json
{
  "method": "GET",
  "url": "https://api.example.com/users",
  "status": 200,
  "ms": 150
}
```

### Error Metadata (PROBLEM / CRASH / TIMEOUT / STUCK)
```json
{
  "sourceLocation": "home_screen.dart:45",
  "triggerAction": {"timestamp": "...", "action": "TAP", "widget": "submit_button"},
  "fingerprint": "ABC12345",
  "trailHash": "DEF67890",
  "files": ["screens/home.dart"],
  "stack": "...",
  "userTrail": [...],
  "routeStack": [...],
  "state": {...},
  "pendingOps": ["fetchUser"],
  "pendingHttp": ["GET /api/users"]
}
```

### Timeout Metadata
```json
{
  "sourceLocation": "api_service.dart:123",
  "triggerAction": {"timestamp": "...", "action": "BUTTON", "button": "refresh"},
  "operation": "fetchUserData",
  "durationMs": 30500,
  "thresholdMs": 30000,
  "userTrail": [...],
  "routeStack": [...]
}
```

### Performance Metadata (Frame Drop / Shader Jank)
```json
{
  "buildMs": 1231,
  "rasterMs": 251,
  "totalMs": 1482,
  "trigger": "navigation",
  "triggerAction": {"timestamp": "...", "action": "NAV_PUSH", "route": "home"},
  "currentRoute": "home",
  "userTrail": [...],
  "routeStack": ["home"],
  "state": {...}
}
```

### Freeze Metadata
```json
{
  "frozenMs": 5000,
  "trigger": "user_interaction",
  "triggerAction": {"timestamp": "...", "action": "TAP", "widget": "submit_button"},
  "currentRoute": "settings",
  "userTrail": [...],
  "pendingOps": [...],
  "pendingHttp": [...],
  "routeStack": [...]
}
```

### File Metadata
```json
{
  "path": "/data/app/file.txt",
  "bytes": 1024,
  "ms": 15
}
```

---

## 7. Quick Reference Card

| Symptom | Search For | Next Step |
|---------|------------|-----------|
| Crash | `CRASH` | Check `sourceLocation` and `triggerAction` |
| Hang | `STUCK` | Check `sourceLocation` and `pendingOps` |
| Network | `HTTP_ERROR` | Check status codes |
| WebSocket | `WS_CONNECT_FAILED`, `WS_SEND_ERROR` | Check connection |
| State | `BLOC_ERROR`, `BLOC_TRANSITION`, `PROVIDER_FAIL` | Check event/state |
| Timeout | `TIMEOUT` | Check `sourceLocation`, `operation`, `thresholdMs` |
| Slow callback | `SLOW_CALLBACK` | Check callback duration and source |

**Flutter-only symptoms** (use `auto_logger` package): Frame drops, Shader jank, UI Frozen, Memory leaks, Plugin issues, Navigation issues.

### Key Metadata Fields to Check First

| Field | What It Tells You |
|-------|-------------------|
| `sourceLocation` | Exact file:line where problem was logged |
| `triggerAction` | User action that triggered the issue |
| `fingerprint` | Unique ID for deduplication (same bug = same fingerprint) |

---

## 8. Log Analysis Script

```bash
#!/bin/bash
# analyze_logs.sh <logfile>

LOG=$1

echo "=== Session Summary ==="
echo "Sessions found:"
grep -oE '\[[A-Z0-9]{8}\]' "$LOG" | sort | uniq -c | sort -rn

echo ""
echo "=== Problems Found ==="
grep -cE "PROBLEM|CRASH|TIMEOUT|STUCK" "$LOG"
echo "problems total"

echo ""
echo "=== Problem Details ==="
grep -E "PROBLEM|CRASH|TIMEOUT|STUCK" "$LOG" | head -20

echo ""
echo "=== HTTP Summary ==="
echo "Requests: $(grep -c "HTTP_START" "$LOG")"
echo "Errors: $(grep -c "HTTP_ERROR" "$LOG")"

echo ""
echo "=== Performance ==="
echo "Slow callbacks: $(grep -c "SLOW_CALLBACK" "$LOG")"

```

---

## 9. Integration with Tools

### Export for Analysis
```dart
// In app - export logs
final logs = logger.talker.history
    .map((e) => e.generateTextMessage())
    .join('\n');
await File('logs.txt').writeAsString(logs);
```

---

## 10. Checklist for Bug Reports

When analyzing logs for bug reports:

- [ ] Session ID identified
- [ ] Problem markers found (CRASH/PROBLEM/etc.)
- [ ] Correlation ID traced
- [ ] User trail extracted (last actions before issue)
- [ ] Component isolated (HTTP/UI/STATE/etc.)
- [ ] Timeline reconstructed
- [ ] Related errors gathered
- [ ] Metadata extracted
- [ ] Root cause hypothesized
