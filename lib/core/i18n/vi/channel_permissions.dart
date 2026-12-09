/// Vietnamese strings for Settings → Channels → Permissions (a Connect
/// device's access level). English string = key.
const Map<String, String> viChannelPermissions = {
  // Levels
  'Full access': 'Toàn quyền',
  'Standard': 'Tiêu chuẩn',
  'Chat only': 'Chỉ chat',
  'View only': 'Chỉ xem',
  'Everything, including plugins, MCP, hooks and files on this computer.':
      'Mọi thứ, kể cả plugin, MCP, hook và tệp trên máy này.',
  'Daily use: chat, Space, code, cowork, wiki. No admin settings.':
      'Dùng hằng ngày: chat, Space, code, cowork, wiki. Không có cài đặt quản trị.',
  'Only chat with its own agents. No other screens.':
      'Chỉ chat với agent của nó. Không có màn nào khác.',
  'Look at everything everyday, change nothing.':
      'Xem mọi thứ hằng ngày, không thay đổi gì.',
  'ACCESS LEVEL': 'MỨC QUYỀN',
  'What the paired phone may do. You can change it later in Permissions.':
      'Điện thoại ghép nối được làm gì. Có thể đổi sau trong Quyền.',
  // Areas
  'Everyday areas': 'Khu vực hằng ngày',
  'Chat and sessions': 'Chat và phiên',
  'Space: notes, calendar, apps': 'Space: ghi chú, lịch, ứng dụng',
  'Code sessions': 'Phiên code',
  'Cowork and kanban': 'Cowork và kanban',
  'Wiki and knowledge': 'Wiki và tri thức',
  'Skills and patterns': 'Skill và pattern',
  'Read and write': 'Đọc và ghi',
  // Admin
  'Admin': 'Quản trị',
  'Never included by write access. Only grant what this device needs.':
      'Quyền ghi không bao gồm phần này. Chỉ cấp đúng thứ thiết bị cần.',
  'Plugins and marketplace': 'Plugin và chợ',
  'Hooks and rules': 'Hook và quy tắc',
  'Models and providers': 'Mô hình và nhà cung cấp',
  'Files and browser on this computer': 'Tệp và trình duyệt trên máy này',
  'Runtimes and sandbox': 'Runtime và sandbox',
  'Access, channels and pairing': 'Truy cập, kênh và ghép nối',
  // Agent
  'Agent for this device': 'Agent cho thiết bị này',
  'Most it may run without asking': 'Mức tối đa được chạy không cần hỏi',
  'Run everything': 'Toàn bộ',
  'Settings → Agent behavior still applies; this only lowers it for chats from this device.':
      'Cài đặt → Hành vi agent vẫn áp dụng; mục này chỉ hạ mức cho chat từ thiết bị này.',
  'Answer permission cards': 'Duyệt thẻ xin quyền',
  'The phone may approve tool calls and plans.':
      'Điện thoại được duyệt lệnh gọi tool và kế hoạch.',
  'Show API keys': 'Hiện khoá API',
  'Off: keys reach the phone as ••••••. Control frames are not end-to-end encrypted.':
      'Tắt: khoá tới điện thoại dưới dạng ••••••. Khung điều khiển chưa mã hoá đầu-cuối.',
  // Activity
  'Activity ({n} blocked)': 'Hoạt động ({n} bị chặn)',
  'Allowed': 'Được phép',
  'API keys hidden': 'Khoá API đã ẩn',
  'Key hidden': 'Khoá đã ẩn',
  'Grant': 'Cấp quyền',
  '{n} blocked': '{n} bị chặn',
  'Nothing yet. Requests from this device since the daemon started show here.':
      'Chưa có gì. Yêu cầu từ thiết bị này kể từ khi daemon chạy sẽ hiện ở đây.',
  // Legacy channels
  'Full access · no level chosen': 'Toàn quyền · chưa chọn mức',
  'This device was paired before access levels existed and still has full access. Pick a level to limit it.':
      'Thiết bị này được ghép nối trước khi có mức quyền nên vẫn toàn quyền. Chọn một mức để giới hạn.',
  '{n} paired device(s) still have full access because they were paired before access levels existed. Open Permissions on each to pick a level.':
      '{n} thiết bị ghép nối vẫn toàn quyền vì được ghép trước khi có mức quyền. Mở Quyền ở từng thiết bị để chọn mức.',
  'See every chat': 'Xem mọi chat',
  'Web and desktop chats, other phones and earlier pairings, Telegram — read only on the phone. Off: only the chats this device started.':
      'Chat web và desktop, điện thoại khác và các lần ghép nối trước, Telegram — điện thoại chỉ xem. Tắt: chỉ các chat thiết bị này tạo.',
  'Write into every chat': 'Ghi vào mọi chat',
  'The phone may also send messages into those chats, such as a web or desktop session. Needs "See every chat" and write on chat.':
      'Điện thoại cũng được gửi tin vào các chat đó, như một phiên web hay desktop. Cần bật "Xem mọi chat" và quyền ghi chat.',
};
