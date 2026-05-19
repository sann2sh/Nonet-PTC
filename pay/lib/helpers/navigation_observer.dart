import 'package:flutter/widgets.dart';

/// Global [RouteObserver] so pages can react when they become visible again.
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

