import 'dart:async';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const blue = Color(0xFF1E9BFF);
const red = Color(0xFFFF2D55);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(MaterialApp(
    title: 'SA.SHOOT',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: blue,
      scaffoldBackgroundColor: Colors.black,
    ),
    home: const MenuScreen(),
  ));
}

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  void open(BuildContext context, String label) {
    final play = label == 'PLAY' || label == 'TRAINING';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => play
            ? const GameScreen()
            : Scaffold(
                appBar: AppBar(title: Text(label)),
                body: Center(child: Text('$label : bientôt disponible')),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text(
                  'SA.SHOOT',
                  style: TextStyle(
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    shadows: [
                      Shadow(color: blue, blurRadius: 24),
                      Shadow(color: red, blurRadius: 48),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final label in [
                      'PLAY',
                      'MULTIPLAYER',
                      'TRAINING',
                      'PROFILE',
                      'SETTINGS',
                    ])
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(180, 52),
                          backgroundColor: label == 'PLAY' ? red : blue,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => open(context, label),
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cible : position et vitesse en fraction de l'écran (0 à 1).
class Target {
  Target(Random r)
      : pos = Offset(0.1 + r.nextDouble() * 0.8, 0.2 + r.nextDouble() * 0.45),
        speed = Offset(
          (r.nextBool() ? 1 : -1) * (0.003 + r.nextDouble() * 0.004),
          (r.nextBool() ? 1 : -1) * (0.002 + r.nextDouble() * 0.003),
        );
  Offset pos;
  Offset speed;
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  static const maxAmmo = 12;
  static const duration = 60;
  static const radius = 34.0;

  final random = Random();
  late List<Target> targets;
  CameraController? camera;
  String? cameraError;
  Timer? loop;
  Offset aim = const Offset(0.5, 0.5);
  int score = 0, ammo = maxAmmo, ticks = 0;
  bool aiming = false, reloading = false, laser = false;

  int get timeLeft => max(0, duration - ticks * 30 ~/ 1000);

  @override
  void initState() {
    super.initState();
    start();
    openCamera();
  }

  Future<void> openCamera() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => camera = controller);
    } catch (e) {
      if (mounted) {
        setState(() => cameraError = 'Caméra indisponible : autorise-la '
            'dans les réglages du téléphone.');
      }
    }
  }

  void start() {
    targets = List.generate(3, (_) => Target(random));
    score = 0;
    ticks = 0;
    ammo = maxAmmo;
    loop?.cancel();
    loop = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      setState(() {
        ticks++;
        for (final t in targets) {
          t.pos += t.speed;
          if (t.pos.dx < 0.08 || t.pos.dx > 0.92) {
            t.speed = Offset(-t.speed.dx, t.speed.dy);
          }
          if (t.pos.dy < 0.18 || t.pos.dy > 0.72) {
            t.speed = Offset(t.speed.dx, -t.speed.dy);
          }
        }
        if (timeLeft == 0) timer.cancel();
      });
    });
  }

  void fire() {
    if (reloading || timeLeft == 0) return;
    if (ammo == 0) return reload();
    final size = MediaQuery.sizeOf(context);
    final point = Offset(aim.dx * size.width, aim.dy * size.height);
    setState(() {
      ammo--;
      laser = true;
      final i = targets.indexWhere((t) =>
          (Offset(t.pos.dx * size.width, t.pos.dy * size.height) - point)
              .distance <=
          radius);
      if (i >= 0) {
        score += 10;
        targets[i] = Target(random);
        HapticFeedback.mediumImpact();
      }
    });
    SystemSound.play(SystemSoundType.click);
    Future.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => laser = false);
    });
  }

  void reload() {
    if (reloading || ammo == maxAmmo) return;
    setState(() => reloading = true);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() {
        ammo = maxAmmo;
        reloading = false;
      });
    });
  }

  @override
  void dispose() {
    loop?.cancel();
    camera?.dispose();
    super.dispose();
  }

  Widget button(String label, Color color, VoidCallback action, double size) {
    return GestureDetector(
      onTapDown: (_) => action(),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.45),
          border: Border.all(color: color, width: 3),
        ),
        child: Text(label,
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final preview = camera?.value.previewSize;
    return Scaffold(
      body: GestureDetector(
        // Glisser le doigt déplace le viseur (plus précis avec AIM).
        onPanUpdate: (d) => setState(() {
          final k = aiming ? 0.6 : 1.4;
          aim = Offset(
            (aim.dx + d.delta.dx * k / size.width).clamp(0.0, 1.0),
            (aim.dy + d.delta.dy * k / size.height).clamp(0.0, 1.0),
          );
        }),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (camera != null && preview != null)
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: preview.width,
                  height: preview.height,
                  child: CameraPreview(camera!),
                ),
              ),
            for (final t in targets)
              Positioned(
                left: t.pos.dx * size.width - radius,
                top: t.pos.dy * size.height - radius,
                child: Container(
                  width: radius * 2,
                  height: radius * 2,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Colors.white, red, Colors.white, red],
                      stops: [0.15, 0.4, 0.65, 1],
                    ),
                    boxShadow: [BoxShadow(color: red, blurRadius: 18)],
                  ),
                ),
              ),
            CustomPaint(painter: HudPainter(aim, laser, aiming)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Stack(
                  children: [
                    Text(
                      'Score $score    Temps $timeLeft s    '
                      '${reloading ? "Rechargement..." : "Munitions $ammo/$maxAmmo"}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                      ),
                    ),
                    Align(
                      alignment: Alignment.topRight,
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: button('FIRE', red, fire, 92),
                    ),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          button('AIM', blue,
                              () => setState(() => aiming = !aiming), 72),
                          const SizedBox(width: 14),
                          button('RELOAD', blue, reload, 72),
                        ],
                      ),
                    ),
                    if (cameraError != null)
                      Align(
                        alignment: const Alignment(0, -0.75),
                        child: Text(cameraError!),
                      ),
                  ],
                ),
              ),
            ),
            if (timeLeft == 0)
              ColoredBox(
                color: Colors.black87,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Score : $score',
                        style: const TextStyle(fontSize: 40)),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => setState(start),
                      child: const Text('Rejouer'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Menu'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Viseur, rayon laser et arme en bas de l'écran.
class HudPainter extends CustomPainter {
  HudPainter(this.aim, this.laser, this.aiming);
  final Offset aim;
  final bool laser, aiming;

  @override
  void paint(Canvas canvas, Size size) {
    final target = Offset(aim.dx * size.width, aim.dy * size.height);
    final muzzle = Offset(size.width / 2, size.height - 80);
    final line = Paint()
      ..color = aiming ? red : blue
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    if (laser) {
      canvas.drawLine(muzzle, target, Paint()
        ..color = red
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 8));
    }

    final r = aiming ? 14.0 : 22.0;
    canvas.drawCircle(target, r, line);
    for (final d in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
      canvas.drawLine(target + d * (r - 5), target + d * (r + 10), line);
    }

    final gun = Path()
      ..moveTo(size.width / 2 - 55, size.height)
      ..lineTo(muzzle.dx - 14, muzzle.dy)
      ..lineTo(muzzle.dx + 14, muzzle.dy)
      ..lineTo(size.width / 2 + 55, size.height)
      ..close();
    canvas.drawPath(gun, Paint()..color = const Color(0xFF2A2F3A));
    canvas.drawPath(gun, line);
  }

  @override
  bool shouldRepaint(HudPainter old) => true;
}
