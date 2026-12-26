import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() => runApp(
  // A failed call is shown to the user, not repeated in the background.
  ProviderScope(retry: (_, _) => null, child: const V2rayBoxApp()),
);
