import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/profile_settings_style.dart';

void main() {
  test('required fields are visibly marked and validation uses red outlines', () {
    final decoration = profileFieldDecoration('Email address', isRequired: true);
    expect(decoration.labelText, 'Email address *');
    expect(decoration.hintText, isNull);
    expect(decoration.floatingLabelBehavior, FloatingLabelBehavior.always);
    expect(profileFieldDecoration('Phone number', hint: 'e.g. 071123456').hintText, isNull);
    expect(decoration.errorBorder, isA<OutlineInputBorder>());
    final border = decoration.errorBorder! as OutlineInputBorder;
    expect(border.borderSide.color, const Color(0xFFD83232));
    expect(profileFieldDecoration('Date of birth (optional)').labelText,
      'Date of birth (optional)');
  });
}
