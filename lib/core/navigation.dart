import 'package:flutter/widgets.dart';

/// Lets code outside the widget tree (namely [PushNotificationsService]'s
/// background/terminated-state notification-tap handling) push a route —
/// there's no [BuildContext] available when a push is tapped while the app
/// was killed. Attached to [MaterialApp.navigatorKey] in app.dart.
final rootNavigatorKey = GlobalKey<NavigatorState>();
