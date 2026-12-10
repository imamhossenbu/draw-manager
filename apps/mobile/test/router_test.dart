import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/router.dart';
import 'package:flutter_test/flutter_test.dart';

String? r(String loc,
        {gate = GateStatus.ok, signedIn = true, loaded = true, err = false, must = false, blocked = false}) =>
    redirectFor(
        location: loc,
        gate: gate,
        signedIn: signedIn,
        profileLoaded: loaded,
        profileError: err,
        mustChangePassword: must,
        blocked: blocked);

void main() {
  test('loading gate goes to splash', () => expect(r('/home', gate: GateStatus.loading), '/splash'));
  test('maintenance gate', () => expect(r('/home', gate: GateStatus.maintenance), '/maintenance'));
  test('force update gate', () => expect(r('/login', gate: GateStatus.forceUpdate, signedIn: false), '/update'));
  test('signed out goes to login', () => expect(r('/c/1', signedIn: false), '/login'));
  test('signup open when signed out', () => expect(r('/signup', signedIn: false), isNull));
  test('forgot open when signed out', () => expect(r('/forgot', signedIn: false), isNull));
  test('profile not loaded goes to splash', () => expect(r('/home', loaded: false), '/splash'));
  test('profile error goes to splash', () => expect(r('/home', err: true), '/splash'));
  test('must change password from home', () => expect(r('/home', must: true), '/change-password'));
  test('must change password from committee', () => expect(r('/c/1', must: true), '/change-password'));
  test('change-password stays when must', () => expect(r('/change-password', must: true), isNull));
  test('blocked user goes to blocked', () => expect(r('/home', blocked: true), '/blocked'));
  test('blocked stays on blocked', () => expect(r('/blocked', blocked: true), isNull));
  test('signed in leaves login', () => expect(r('/login'), '/home'));
  test('signed in leaves change-password when done', () => expect(r('/change-password'), '/home'));
  test('signed in leaves splash', () => expect(r('/splash'), '/home'));
  test('signed in leaves blocked when unblocked', () => expect(r('/blocked'), '/home'));
  test('committee routes open', () => expect(r('/c/1/invite'), isNull));
  test('root goes to home when signed in', () => expect(r('/'), '/home'));
  test('root goes to login when signed out', () => expect(r('/', signedIn: false), '/login'));
  test('root keeps the gate when profile not loaded', () => expect(r('/', loaded: false), '/splash'));
  test('root keeps must-change-password', () => expect(r('/', must: true), '/change-password'));
  test('signed out stays on splash during load', () => expect(r('/splash', gate: GateStatus.loading), isNull));
}
