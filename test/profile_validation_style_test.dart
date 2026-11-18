import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/home/widgets/profile_settings_style.dart';

void main() {
  test('required fields are visibly marked and validation uses red underlines', () {
    final decoration = profileFieldDecoration('Email address', isRequired: true);
    expect(decoration.labelText, 'Email address *');
    expect(decoration.hintText, isNull);
    expect(decoration.floatingLabelBehavior, FloatingLabelBehavior.always);
    expect(profileFieldDecoration('Phone number', hint: 'e.g. 071123456').hintText, 'e.g. 071123456');
    expect(decoration.errorBorder, isA<UnderlineInputBorder>());
    final border = decoration.errorBorder! as UnderlineInputBorder;
    expect(border.borderSide.color, const Color(0xFFD83232));
    expect(profileFieldDecoration('Date of birth (optional)').labelText,
      'Date of birth (optional)');
  });
}
