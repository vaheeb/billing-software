import 'package:flutter/material.dart';

import '../app/smart_invoice_logo.dart';
import '../app/theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SmartInvoiceLogo(size: 84),
            const SizedBox(height: 18),
            const Text('SmartInvoice',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                )),
            const SizedBox(height: 16),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: VybixColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
