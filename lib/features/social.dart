import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/ui.dart';

const links = {
  '@dawudisin': 'https://t.me/dawudisin',
  '@zeroclub061': 'https://www.instagram.com/zeroclub061/',
  '09375397159': 'https://wa.me/989375397159',
};
Future<void> openContact(String handle) async {
  try {
    if (await launchUrl(
      Uri.parse(links[handle]!),
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }
  } catch (_) {}
  toast('باز کردن پیوند ممکن نیست');
}

class Social extends StatelessWidget {
  const Social({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      heading('ارتباط با کافه زیرو کلاب'),
      box(
        Column(
          children: [
            for (final (handle, icon, color) in [
              (
                '@zeroclub061',
                FontAwesomeIcons.instagram,
                const Color(0xffffa3c9),
              ),
              ('09375397159', FontAwesomeIcons.whatsapp, green),
            ])
              Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: FaIcon(icon, color: color),
                  title: Text(
                    handle,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: style(16),
                  ),
                  trailing: const Icon(Icons.open_in_new, size: 17),
                  onTap: () => openContact(handle),
                ),
              ),
          ],
        ),
        pad: 10,
      ),
      gap,
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('طراحی و توسعه توسط', style: style(13, dim)),
          TextButton(
            onPressed: () => openContact('@dawudisin'),
            child: const Text('@dawudisin', textDirection: TextDirection.ltr),
          ),
          const FaIcon(FontAwesomeIcons.telegram, color: dim, size: 17),
        ],
      ),
    ],
  );
}
