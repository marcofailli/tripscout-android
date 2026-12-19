from pathlib import Path
import re
p = Path('/workspace/hermes/progetti/tripscout-app/lib/main.dart')
s = p.read_text()
s = s.replace("  Widget _summaryTitle() =>\n      String _summaryTitle() => tr('summary_from', [_home.text.trim(), _where.text.trim()]);",
              "  String _summaryTitle() => tr('summary_from', [_home.text.trim(), _where.text.trim()]);")
s = s.replace("    WidgetSpan word(String keyValue, String text, VoidCallback onTap, Key key) => WidgetSpan(\n        WidgetSpan(\n          alignment: PlaceholderAlignment.baseline,\n          baseline: TextBaseline.alphabetic,\n          child: SlotWord(\n            key: key,\n            text: text,\n            style: style,\n            semanticsLabel: tr('change_slot', [text]),\n            onTap: onTap,\n          ),\n        );",
              "    WidgetSpan word(String keyValue, String text, VoidCallback onTap, Key key) => WidgetSpan(\n        alignment: PlaceholderAlignment.baseline,\n        baseline: TextBaseline.alphabetic,\n        child: SlotWord(\n          key: key,\n          text: text,\n          style: style,\n          semanticsLabel: tr('change_slot', [text]),\n          onTap: onTap,\n        ),\n      );")
# handle current broken form if slightly different
s = re.sub(r"WidgetSpan word\(String keyValue, String text, VoidCallback onTap, Key key\) => WidgetSpan\(\s*WidgetSpan\(", "WidgetSpan word(String keyValue, String text, VoidCallback onTap, Key key) => WidgetSpan(", s)
# remove one extra closing if needed: inspect later
for old, new in [('s10', 's8'), ('s14', 's12'), ('s6', 's4'), ('s7', 's8'), ('s18', 's16'), ('s22', 's20'), ('s26', 's24'), ('s30', 's32')]:
    s = re.sub(r'(?<![A-Za-z0-9_])' + old + r'(?![A-Za-z0-9_])', new, s)
p.write_text(s)
print('done')
