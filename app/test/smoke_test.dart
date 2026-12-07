import 'package:flutter_test/flutter_test.dart';
import 'package:manku/app.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('app boots', (tester) async {
    await tester.pumpWidget(const MankuApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
