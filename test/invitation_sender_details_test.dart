import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/invitation_sender_details.dart';

void main() {
  testWidgets('invitation shows full name and email, or either independently',
      (tester) async {
    Future<void> pump({String? name, String? email}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: InvitationSenderDetails(name: name, email: email)),
      ));
    }

    await pump(name: 'Elena Petrova', email: 'elena@example.test');
    expect(find.text('Invited by'), findsOneWidget);
    expect(find.text('Elena Petrova'), findsOneWidget);
    expect(find.text('elena@example.test'), findsOneWidget);

    await pump(name: 'Elena Petrova');
    expect(find.text('Elena Petrova'), findsOneWidget);

    await pump(email: 'elena@example.test');
    expect(find.text('elena@example.test'), findsOneWidget);

    await pump(name: 'elena@example.test', email: 'elena@example.test');
    expect(find.text('elena@example.test'), findsOneWidget);

    await pump();
    expect(find.text('Sender details not available yet'), findsOneWidget);
    expect(find.text('Trip owner'), findsNothing);
  });
}
