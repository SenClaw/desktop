@Tags(['screenshot'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:senclaw_desktop/theme/tokens.dart';
import 'package:senclaw_desktop/widgets/ui/ui.dart';

import '../support/design_shot.dart';

class _Section extends StatelessWidget {
  const _Section(this.title, this.note, this.children);
  final String title;
  final String note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ScCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(title,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(note,
                        maxLines: 2,
                        style: scMono(size: 11, color: c.textMuted))),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

Widget _swatch(BuildContext context, String name, Color color) {
  final c = context.colors;
  return SizedBox(
    width: 110,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
            height: 36,
            decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.borderStrong))),
        const SizedBox(height: 4),
        Text(name, style: scMono(size: 11, color: c.textPrimary)),
      ],
    ),
  );
}

class _Gallery extends StatefulWidget {
  const _Gallery();
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  String seg = 'graph';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void noop() {}
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section('Màu', 'AppColors + AppTokens', [
          Wrap(spacing: 10, runSpacing: 10, children: [
            _swatch(context, 'bg', c.bg),
            _swatch(context, 'sidebar', c.sidebar),
            _swatch(context, 'surface', c.surface),
            _swatch(context, 'raised', c.surfaceRaised),
            _swatch(context, 'accent', c.accent),
            _swatch(context, 'success', c.success),
            _swatch(context, 'warning', c.warning),
            _swatch(context, 'danger', c.danger),
            _swatch(context, 'cyan', c.cyan),
            _swatch(context, 'purple', c.purple),
          ]),
        ]),
        _Section('Nút', 'ScButton · primary / normal / danger / ghost · md 30 / sm 26 · icon', [
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ScButton(label: 'Tạo mới', icon: Icons.add, variant: ScButtonVariant.primary, onPressed: noop),
            ScButton(label: 'Nhập JSON', onPressed: noop),
            ScButton(label: 'Xoá', variant: ScButtonVariant.danger, onPressed: noop),
            ScButton(label: 'Huỷ', variant: ScButtonVariant.ghost, onPressed: noop),
            ScButton(label: 'Chạy', size: ScButtonSize.sm, variant: ScButtonVariant.primary, onPressed: noop),
            ScButton(label: 'Sửa', size: ScButtonSize.sm, onPressed: noop),
            ScButton(label: 'Dừng', size: ScButtonSize.sm, variant: ScButtonVariant.danger, onPressed: noop),
            ScButton.icon(icon: Icons.refresh, onPressed: noop),
            ScButton.icon(icon: Icons.close, size: ScButtonSize.sm, onPressed: noop),
            const ScButton(label: 'Tắt', onPressed: null),
          ]),
        ]),
        _Section('Pill trạng thái', 'ScPill · ok / danger / warning / accent / cyan / purple / neutral · mono · ScStatusDot', [
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: const [
            ScPill('đang chạy', tone: ScTone.ok),
            ScPill('lỗi', tone: ScTone.danger),
            ScPill('tạm dừng', tone: ScTone.warning),
            ScPill('mới', tone: ScTone.accent),
            ScPill('seatbelt', tone: ScTone.cyan),
            ScPill('plugin', tone: ScTone.purple),
            ScPill('có sẵn'),
            ScPill('PreToolUse', mono: true),
            ScStatusDot(label: 'đã kết nối'),
            ScStatusDot(tone: ScTone.danger, label: 'ngắt'),
          ]),
        ]),
        _Section('Đầu trang', 'ScPageHeader(title, subtitle, actions) + ScFilterBar(chips, search)', [
          ScPageHeader(
            title: 'MCP server',
            subtitle: 'Tool từ các server mà agent gọi được',
            actions: [
              ScButton(label: 'Nhập JSON', onPressed: noop),
              ScButton(label: 'Server', icon: Icons.add, variant: ScButtonVariant.primary, onPressed: noop),
            ],
          ),
          const SizedBox(height: 12),
          ScFilterBar(
            chips: [
              ScFilterChip(label: 'Tất cả', count: 7, selected: true, onTap: noop),
              ScFilterChip(label: 'Global', count: 3, onTap: noop),
            ],
            trailing: const ScSearchField(hint: 'Tìm…'),
          ),
          const SizedBox(height: 10),
          const ScPageHeader(title: 'Tiêu đề trong tab', subtitle: 'Compact 15/600', compact: true),
        ]),
        _Section('Thẻ', 'ScCard · ScStatCard · ScAddCard · ScLetterIcon', [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: ScCard(
                raised: true,
                selected: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: const [
                    ScLetterIcon('Reach'),
                    SizedBox(width: 8),
                    Text('Reach', style: TextStyle(fontWeight: FontWeight.w700)),
                    Spacer(),
                    ScPill('chạy', tone: ScTone.ok),
                  ]),
                  const SizedBox(height: 6),
                  Text('Đọc web, mạng xã hội', style: TextStyle(color: c.textMuted, fontSize: 12)),
                  const SizedBox(height: 10),
                  ScButton(label: 'Mở', size: ScButtonSize.sm, onPressed: noop),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
                child: ScStatCard(raised: true, label: '7 ngày', value: '1,2M', caption: 'vào 0,98M · ra 0,22M')),
            const SizedBox(width: 12),
            Expanded(child: ScAddCard(label: '+ Thêm', onTap: noop, minHeight: 120)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            const ScLetterIcon('Notes'),
            const SizedBox(width: 8),
            const ScLetterIcon('Kanban'),
            const SizedBox(width: 8),
            const ScLetterIcon('Mail'),
            const SizedBox(width: 16),
            const ScLetterIcon('Reach', size: 22),
            const SizedBox(width: 8),
            const ScLetterIcon('Facebook', size: 22),
            const SizedBox(width: 8),
            const ScLetterIcon('Zeach', size: 22),
          ]),
        ]),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section('Chữ và kích thước', 'ScPageHeader · ScSectionLabel', [
          Text('Tiêu đề trang 20/700', style: TextStyle(color: c.textPrimary, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Phụ đề, mô tả 12 muted', style: TextStyle(color: c.textMuted, fontSize: 12)),
          const SizedBox(height: 6),
          const ScSectionLabel('Nhãn nhóm 10.5 upper'),
          const SizedBox(height: 6),
          Text('mono 12 · đường dẫn, id, số', style: scMono(size: 12, color: c.textPrimary)),
        ]),
        _Section('Chip lọc và phân đoạn', 'ScFilterChip (cao 28, không giãn ngang) · ScSegmented', [
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ScFilterChip(label: 'Tất cả', count: 12, selected: true, onTap: noop),
            ScFilterChip(label: 'Đang chạy', count: 3, onTap: noop),
            ScFilterChip(label: 'Lỗi', count: 1, onTap: noop),
            ScSegmented<String>(
              segments: const [
                ScSegment('graph', 'Đồ thị'),
                ScSegment('data', 'Dữ liệu'),
                ScSegment('facts', 'Fact'),
              ],
              value: seg,
              onChanged: (v) => setState(() => seg = v),
            ),
          ]),
        ]),
        _Section('Ô nhập', 'ScSearchField · switch', [
          Row(children: [
            const ScSearchField(hint: 'Tìm…', width: 240),
            const SizedBox(width: 12),
            Switch(value: true, onChanged: (_) {}),
            Switch(value: false, onChanged: (_) {}),
          ]),
        ]),
        _Section('Bảng', 'ScTableCard(columns) + ScTableRow · dòng 44 · tiêu đề 11 UPPER', [
          ScTableCard(
            minWidth: 420,
            columns: const [
              ScTableColumn('Tên', flex: 3),
              ScTableColumn('Nguồn', flex: 2),
              ScTableColumn('Trạng thái', flex: 2),
              ScTableColumn('', width: 80),
            ],
            rows: [
              ScTableRow(cells: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('github', style: scMono(color: c.textPrimary)),
                  Text('npx server-github', style: TextStyle(color: c.textMuted, fontSize: 12)),
                ]),
                const ScPill('Global'),
                const ScPill('đã kết nối', tone: ScTone.ok),
                ScButton(label: 'Sửa', size: ScButtonSize.sm, onPressed: noop),
              ]),
              ScTableRow(selected: true, onTap: noop, cells: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('postgres', style: scMono(color: c.textPrimary)),
                  Text('uvx mcp-postgres', style: TextStyle(color: c.textMuted, fontSize: 12)),
                ]),
                const ScPill('Dự án'),
                const ScPill('lỗi', tone: ScTone.danger),
                ScButton(label: 'Thử lại', size: ScButtonSize.sm, onPressed: noop),
              ], expanded: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Chi tiết mở rộng dưới dòng', style: TextStyle(color: c.textMuted, fontSize: 12)),
              )),
            ],
          ),
        ]),
        _Section('Nhóm cài đặt và chi tiết', 'ScGroupCard + ScRow · ScKeyValue', [
          ScGroupCard(
            raised: true,
            title: 'Khởi động',
            children: [
              ScSwitchRow(
                  label: 'Mở khi đăng nhập',
                  description: 'Chạy ẩn trên thanh menu',
                  value: true,
                  onChanged: (_) {}),
              ScRow(label: 'Ngôn ngữ', control: ScButton(label: 'Tiếng Việt', onPressed: noop)),
            ],
          ),
          const ScKeyValue(label: 'Bank', value: 'Cá nhân'),
          const ScKeyValue(label: 'Trích lúc', value: '06/12 12:41', mono: true),
        ]),
        const _Section('Tiến độ, trống, log', 'ScProgress · ScEmpty · ScLogView', [
          ScProgress(value: 0.62, trailing: '620/1000'),
          SizedBox(height: 10),
          SizedBox(height: 12),
          _EmptyDemo(),
          SizedBox(height: 12),
          ScLogView(text: '12:04 INFO ready\n12:05 WARN retry\n12:06 ERROR connection refused'),
        ]),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ScPageHeader(
              title: 'Component chung',
              subtitle: 'Mọi màn dùng đúng các khối này'),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: 16),
                Expanded(child: right),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDemo extends StatelessWidget {
  const _EmptyDemo();
  @override
  Widget build(BuildContext context) => ScEmpty(
      message: 'Chưa có tiến trình nào',
      action: ScButton(label: 'Tạo', icon: Icons.add, size: ScButtonSize.sm, onPressed: () {}));
}

void main() {
  testWidgets('Components', (tester) async {
    await designShot(tester,
        name: 'Components', child: const _Gallery(), size: const Size(1364, 1400));
    expect(tester.takeException(), isNull);
  });
}
