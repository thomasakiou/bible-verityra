import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class VerityraLoader extends StatefulWidget {
  final String? message;
  final double size;

  const VerityraLoader({super.key, this.message, this.size = 56});

  @override
  State<VerityraLoader> createState() => _VerityraLoaderState();
}

class _VerityraLoaderState extends State<VerityraLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, child) {
                final pulse = 0.92 + 0.10 * (0.5 - (_ctrl.value - 0.5).abs()) * 2;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scale: pulse,
                      child: Container(
                        width: widget.size + 18,
                        height: widget.size + 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: VerityraTheme.gold.withValues(alpha: 0.35),
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: widget.size + 10,
                      height: widget.size + 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.8,
                        valueColor: const AlwaysStoppedAnimation<Color>(VerityraTheme.gold),
                      ),
                    ),
                    child!,
                  ],
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/images/verityra_logo.png',
                  width: widget.size * 0.72,
                  height: widget.size * 0.72,
                ),
              ),
            ),
            if (widget.message != null) ...[
              const SizedBox(height: 14),
              Text(
                widget.message!,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class VerityraSplashScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const VerityraSplashScreen({super.key, required this.onFinished});

  @override
  State<VerityraSplashScreen> createState() => _VerityraSplashScreenState();
}

class _VerityraSplashScreenState extends State<VerityraSplashScreen> with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

    _scaleAnim = CurvedAnimation(parent: _introCtrl, curve: Curves.easeOutBack);
    _fadeAnim = CurvedAnimation(parent: _introCtrl, curve: Curves.easeIn);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(
      CurvedAnimation(parent: _introCtrl, curve: Curves.easeOutCubic),
    );

    _introCtrl.forward();
    Future.delayed(const Duration(milliseconds: 1850), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF101A30), VerityraTheme.navy, Color(0xFF243B68)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),
              FadeTransition(
                opacity: _fadeAnim,
                child: ScaleTransition(
                  scale: _scaleAnim,
                  child: AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, child) {
                      final glow = 0.20 + (_pulseCtrl.value * 0.28);
                      final ringScale = 1.0 + (_pulseCtrl.value * 0.12);
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: ringScale,
                            child: Container(
                              width: 142,
                              height: 142,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: VerityraTheme.gold.withValues(alpha: glow),
                                    blurRadius: 34,
                                    spreadRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          child!,
                        ],
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Image.asset(
                        'assets/images/verityra_logo.png',
                        width: 118,
                        height: 118,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: const Column(
                    children: [
                      Text(
                        'VERITYRA BIBLE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2.2,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Read. Discover. Understand. Grow.',
                        style: TextStyle(
                          color: VerityraTheme.gold,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: SizedBox(
                  width: 140,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      valueColor: const AlwaysStoppedAnimation<Color>(VerityraTheme.gold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
