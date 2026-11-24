import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RequestErrorService {
  RequestErrorService._();

  static String messageFor(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException) {
      return 'Connection problem. Check your internet and try again.';
    }

    final String? code = error is FirebaseException
        ? error.code
        : error is FirebaseAuthException
            ? error.code
            : null;

    switch (code) {
      case 'network-request-failed':
      case 'unavailable':
      case 'deadline-exceeded':
        return 'Connection problem. Check your internet and try again.';
      case 'permission-denied':
        return 'You do not have permission to do that.';
      case 'unauthenticated':
        return 'Your session expired. Sign in again and retry.';
      case 'resource-exhausted':
        return 'The service is busy right now. Please try again shortly.';
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-credential':
        return 'The email or password is incorrect.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'email-already-in-use':
        return 'An account already exists for this email.';
      case 'weak-password':
        return 'Choose a stronger password and try again.';
      case 'user-disabled':
        return 'This account has been disabled. Contact support.';
      case 'invalid-verification-code':
        return 'That verification code is invalid. Request a new one.';
      case 'expired-action-code':
        return 'That verification link has expired. Request a new one.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment and try again.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }

  static void show(
    BuildContext context,
    Object error, {
    VoidCallback? onRetry,
  }) {
    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          context: ErrorDescription('while showing a request error'),
        ),
      );
      return;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(messageFor(error)),
          action: onRetry == null
              ? null
              : SnackBarAction(label: 'Try again', onPressed: onRetry),
          duration: const Duration(seconds: 5),
        ),
      );
  }
}
