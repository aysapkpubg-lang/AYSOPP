// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

// صور ميفو على الويب تُعرض بعنصر <img> الخاص بالمتصفح، فلا يفرض عليها CORS كما يفعل fetch في Flutter Web.
final Set<String> _registered = <String>{};

Widget webAvatarImage(String url, double size) {
  final viewType = 'mivo-avatar-${url.hashCode}';
  if (_registered.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final img = html.ImageElement(src: url)
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.border = 'none';
      return img;
    });
  }
  return SizedBox(
    width: size,
    height: size,
    child: HtmlElementView(viewType: viewType),
  );
}
