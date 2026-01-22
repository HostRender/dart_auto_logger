## 1.0.0

- Initial release
- Automatic logging for HTTP, file operations, timers, errors, and print statements
- User trail tracking with hash for deduplication
- Loading monitor with stuck operation detection
- Correlation IDs for request tracing
- 9 custom exception types (NetworkException, ValidationException, NotFoundException, StateException, AppTimeoutException, PermissionException, AuthenticationException, StorageException, ParseException)
- 9 validation utilities (notNull, notEmpty, listNotEmpty, positive, nonNegative, inRange, percentage, email, isTrue)
- Integration helpers for BLoC, Riverpod, Drift SQL, gRPC, WebSocket
- Cross-platform WebSocket logging
- Pure Dart with no Flutter dependencies - ideal for Appwrite functions
