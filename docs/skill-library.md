# Kho skill cho Agent Trading Group

**Thiết kế và ghi chú triển khai · 31/12/2026**

### Phạm vi đã triển khai

**Config → Skills** là kho skill dùng chung. Tại đây quản trị viên soạn thảo, nhập và xuất Markdown, phát hành, khôi phục phiên bản và theo dõi đồng bộ. Mỗi agent được cấu hình riêng tại **Groups → Agents** với model, system prompt, tool và skill của chính nó. Prompt có thể tự viết hoặc bắt đầu từ mẫu. Quyền sửa graph là tool **Update graph** trong danh sách tool. Role chỉ còn là mã và tên, không mang cấu hình mặc định.

Khi lưu một agent, backend đẩy cấu hình mới tới nhóm đang kết nối. Agent áp dụng từ discussion kế tiếp. Gỡ skill dừng discussion đang chạy, còn tắt **Update graph** bị chặn ngay ở server. Nhóm offline nhận cấu hình mới nhất khi kết nối lại. **Groups → Agents** và **Topology** hiển thị trạng thái đồng bộ mà agent báo về.

Phần còn lại ghi lại thiết kế ban đầu, trong đó skill được kế thừa từ role. Bản triển khai lưu thẳng danh sách trên member qua `trading_group_members.skills` và `tools`, không còn quy tắc kế thừa, bổ sung hoặc loại trừ. Mỗi bản phát hành được định danh bằng UUID của skill và số phiên bản. Agent chỉ giữ bản đã kiểm tra trong RAM. API dùng `POST /api/skills/{id}/toggle` để tạm dừng hoặc bật lại, `POST /api/skills/sync/{group_id}` để yêu cầu đối soát. Các thay đổi nội dung dùng `If-Match`.

Khi nâng cấp, chạy `alembic upgrade head`, cập nhật Dashboard và khởi động lại agent với backend mới. Migration `20261231_agent_config` chép cấu hình đang có hiệu lực vào từng agent nên hành vi không đổi. Kiểm tra các tên skill bị đánh dấu thiếu trong biểu mẫu agent và nhập thủ công những tài liệu riêng. Chỉ thay đổi phân quyền sau khi agent đã báo đồng bộ.

## 1. Quyết định chính

Quản trị viên soạn một skill trên TradingOS, xem các nhóm chịu ảnh hưởng rồi phát hành. Backend quản lý phiên bản và quyền. Agent nhận thông báo riêng, tải đúng phần thay đổi và xác nhận khi đã áp dụng. Người dùng có thể kiểm tra từng nhóm đang dùng bản nào, gồm cả nhóm đang chờ kết nối lại.

Ba thao tác cần tách rõ trên giao diện.

| Thao tác | Hệ quả | Cách khôi phục |
| --- | --- | --- |
| Gỡ khỏi một member | Chỉ member đó mất quyền. Nhóm vẫn giữ nội dung nếu member khác cần. | Chọn kế thừa hoặc gán lại. |
| Tạm tắt | Mọi nhóm mất quyền sử dụng và gỡ bản đang dùng. Các liên kết được giữ. | Bật lại để phân phối cho những nơi còn được gán. |
| Xóa khỏi kho | Gỡ khỏi role, cấu hình riêng và bộ nhớ agent. Giữ lịch sử phía quản trị và discussion. | Khôi phục thành bản nháp, phát hành rồi gán lại có chủ đích. |

Đây là xóa mềm có thu hồi. Xóa vĩnh viễn nội dung lưu trữ trên server là một chính sách riêng. Không thể xóa từ xa trên máy mất kết nối ngay lúc bấm nút, hoặc rút lại phần nội dung LLM đã đọc.

## 2. Những gì đã kiểm chứng

Đối chiếu backend `94eb6b0`, frontend `1c4bd4c` và agent `c55156e` cùng các thay đổi tìm kiếm trong workspace.

| Mã hiện tại | Hệ quả cho thiết kế |
| --- | --- |
| Frontend `app/(dashboard)/basic-config/_basic-config-client.tsx` nhập tên thư mục bằng chuỗi phân cách dấu phẩy. Backend `app/schemas/bot_role.py` kiểm tra cú pháp, tối đa 32 tên. | Cần danh mục thật và bộ chọn. Kiểm tra tồn tại cả khi gọi thẳng API. |
| `app/api/websocket/event_gateway.py::_build_trading_group_config` gửi `m.role.skills` cho mọi member dùng chung role. | Thêm lựa chọn riêng theo member để một Leader chạy độc lập có thể dùng ít skill hơn. |
| `app/api/routes/bot_role.py::configure_policy` và `trading_group.py::_notify_trading_group_config_updated` đã gửi cấu hình theo kết nối riêng. | Tận dụng `send_private_config`. Không phát nội dung hoặc thông tin đăng nhập cho toàn hệ thống. |
| Agent `tool_registry.py::for_member` tự thêm `read_skill`. `tools/skill.py` kiểm tra danh sách rồi đọc toàn bộ `skills/<name>/SKILL.md`. | Giữ API tool. Bổ sung bộ phân giải theo ID, phiên bản, member và quyền hiệu lực. |
| `main.py` đợi `discuss()` ngay trong vòng lặp nhận tin. `vendor/ws_client.py` chuyển ACK khi kết nối lại thành bản cập nhật cấu hình. | Tin đẩy có thể chờ hết discussion. Cần một tác vụ đọc socket duy nhất tách khỏi hàng đợi chạy discussion. |
| `app/schemas/topology.py::GroupRuntime` từ chối trường lạ. `connection_monitor.LiveSession.report` thay cả bản báo cáo. | Thêm trường tùy chọn có thương lượng phiên bản và gửi kèm mọi lần báo cáo. Không tự ý nhét trường vào client cũ. |

**Thử nghiệm trên dữ liệu tạm**. FastAPI TestClient, SQLite trong RAM và `SkillTool` thật cho kết quả sau. Gán `example_strategy` đọc được. Gán tên hợp lệ `demo-remote-missing` nhận được sự kiện cập nhật nhưng tool báo thiếu file. Gửi danh sách rỗng khiến tool từ chối đọc. Kết nối lại vẫn nhận danh sách rỗng. Bốn kiểm thử backend về hợp đồng graph và role, 11 kiểm thử member và hai kiểm thử quyền worker đều đạt. Đây là kiểm tra nền hiện tại, chưa kiểm thử tính năng phân phối mới trên dịch vụ thật.

## 3. Trải nghiệm quản trị

- **Config → Kho skill**. Danh sách tên, mô tả ngắn về lúc nên dùng, phiên bản đang chạy, nháp chưa phát hành, kích thước, số role, member và group sử dụng. Lọc theo trạng thái và tìm theo tên. Mở chi tiết để soạn Markdown, xem thay đổi, nơi sử dụng, phiên bản, tình trạng phân phối.
- **Basic Config → Bot Roles**. Thay ô nhập tên bằng bộ chọn nhiều skill, có mô tả, cảnh báo chi phí token và công cụ liên quan. Hiện số group sẽ thay đổi trước khi lưu. Danh sách quyền tool tiếp tục được quản lý riêng.
- **Trading Groups → Edit Member**. Mặc định kế thừa role. Mỗi skill cho phép chọn kế thừa, bổ sung hoặc loại trừ. Hiện lý do có quyền, trạng thái thực tế và công cụ còn thiếu. Một tùy chọn “Không dùng skill” chặn cả những skill role sẽ thêm sau này.
- **Topology / chi tiết group**. Hiện số bản sẵn sàng, số chờ cập nhật và lỗi gần nhất. Nhấn vào để xem phiên bản đích, phiên bản đã xác nhận, lần đồng bộ gần nhất, nguyên nhân và nút yêu cầu đồng bộ lại.
- **Discussion**. Lưu ID, tên, phiên bản và member thực sự gọi `read_skill`. Ghi riêng danh sách khả dụng nếu cần điều tra. Không đưa cả Markdown vào log hoặc trang công khai.

Ví dụ, hai Leader dùng cùng role. Leader BTC kế thừa `event-impact`. Leader ETH loại trừ skill này và bổ sung `position-review`. Phát hành lại `event-impact` chỉ làm đổi trạng thái những group thực sự dùng nó. Trong cùng một group, hai member dùng chung nội dung thì agent tải một lần, vẫn kiểm tra quyền từng người khi đọc.

## 4. Nội dung, token và phiên bản

MVP chỉ phân phối hướng dẫn Markdown UTF-8. Admin điền tên hiển thị, tên kỹ thuật bất biến, mô tả “Khi nào nên dùng”, nội dung và danh sách tool tham khảo. Nếu nhập hoặc xuất `SKILL.md`, tách metadata bằng bộ đọc YAML an toàn và tạo lại phần đầu khi xuất. Bản đầu không nhận script, ZIP, URL tải tùy ý hay lệnh cài đặt.

Theo [đặc tả Agent Skills](https://agentskills.io/specification), tên mới nên có 1–64 ký tự thường, số và dấu gạch nối đơn. Giữ bí danh cũ như `example_strategy` trong giai đoạn chuyển đổi. Tên hiển thị có thể đổi tự do. ID UUID là khóa chính, không suy ra đường dẫn từ tên do người dùng nhập.

Theo [hướng dẫn tích hợp Agent Skills](https://agentskills.io/client-implementation/adding-skills-support), chỉ đưa tên và mô tả ngắn vào prompt. Thân skill chỉ vào context khi model gọi `read_skill`. Tải trước về agent và đọc vào context là hai việc khác nhau. Không phát sinh lượt gọi LLM khi lưu hoặc đồng bộ. Đặt giới hạn ban đầu 64 KiB cho một thân Markdown, mô tả tối đa 200 ký tự, cảnh báo khi tài liệu dài. Ước tính token cần ghi rõ tokenizer tham chiếu.

Đối chiếu `oh-my-pi-19.9.0/packages/coding-agent/src/skillshare/{manifest,installer}.ts` trong workspace. Áp dụng nguyên tắc tách danh sách cần có khỏi phiên bản đã cài, xác minh nội dung trước khi dùng và chỉ dọn bản không còn tham chiếu. Với tài liệu nhỏ, đề xuất bộ nhớ riêng trong tiến trình cho từng group để tránh ghi đè thư mục đóng gói và không để file thừa khi agent bị tắt. Chỉ cân nhắc cache đĩa khi có số đo tải lại đáng kể.

### Vòng đời

1. **Lưu nháp** chỉ thay đổi dữ liệu soạn thảo. Chưa có agent nào nhận bản nháp.
2. **Phát hành** tạo một bản bất biến. Bản trùng nội dung và metadata hiện tại không tăng phiên bản. Nếu đang tắt, phát hành vẫn giữ trạng thái tắt.
3. **Quay lại** sao chép phiên bản đã chọn thành một bản phát hành mới. Ví dụ, phục hồi nội dung v2 khi đang chạy v4 sẽ tạo v5. Lịch sử discussion vẫn trỏ đúng v4.
4. **Thu hồi** khi tắt, xóa hoặc mất quyền. Tính nhóm chịu ảnh hưởng trước khi xóa liên kết. Gỡ quyền ngay ở server, dọn cache đã quản lý ở agent, chờ xác nhận. Mỗi thao tác ghi nhật ký người thực hiện và thời điểm.

## 5. Dữ liệu và phân quyền

| Bản ghi đề xuất | Trường chính |
| --- | --- |
| `skills` | `id`, `slug` duy nhất và được giữ cả khi xóa mềm, `published_version`, `enabled`, `deleted_at`, `edit_revision` |
| `skill_drafts` | `skill_id`, `base_version`, title, description, body, tool gợi ý, người sửa, thời gian sửa |
| `skill_versions` | Khóa `(skill_id, version)`, metadata, body, SHA-256 của chính xác byte UTF-8 sẽ tải, kích thước, người phát hành, thời điểm, phiên bản nguồn khi khôi phục |
| `role_skills` | Khóa `(role_id, skill_id)`. Một skill có thể được nhiều role sử dụng. |
| `member_skill_rules` | Khóa `(member_id, skill_id)`, hành động `include` hoặc `exclude`. Không có hàng nghĩa là kế thừa. |
| `trading_group_members` | `skills_disabled` mặc định false để hỗ trợ tắt toàn bộ cho riêng member. |
| `trading_groups` | `skill_revision` tăng theo trạng thái hiệu lực của group. `min_skill_revision` đánh dấu lần thu hồi gần nhất khi cần ngăn quyết định cũ. Tách khỏi `access_revision` dùng cho khóa và quyền truy cập. |
| `skill_audit` | Ai thay đổi, thay đổi gì, bản trước và sau, nhóm bị ảnh hưởng, thời gian. Không chứa token. |

Quyền hiệu lực bằng tập được gán theo role hợp với các bổ sung của member, trừ phần loại trừ, rồi lọc chỉ những bản đã phát hành, đang bật và còn tồn tại. Member tắt toàn bộ luôn nhận tập rỗng. Khóa duy nhất ngăn một member vừa thêm vừa loại cùng skill. Khi đổi role, hiển thị rồi đặt lại luật riêng để tránh giữ quyền từ vai trò cũ. Giữ trần 32 skill hiệu lực trên mỗi member và kiểm tra cả thay đổi từ role.

Trong một transaction, khóa dữ liệu liên quan theo thứ tự ổn định, tính quyền trước và sau, sửa liên kết, tăng số phiên bản của từng group thay đổi và ghi audit. Tăng cả khi nhóm offline hoặc disabled. Chỉ gửi thông báo sau commit. Tên nhóm thay đổi không ảnh hưởng vì dùng UUID. Khi hai admin cùng sửa, yêu cầu `If-Match` và trả `412` nếu bản đang chỉnh đã cũ, kèm lựa chọn so sánh lại trên UI. [RFC 9110, mục 13.1](https://www.rfc-editor.org/rfc/rfc9110.html#section-13.1).

## 6. Giao thức đề xuất

### API quản trị và agent

| Phạm vi | API | Mục đích |
| --- | --- | --- |
| Admin | `GET/POST /api/skills` | Liệt kê metadata hoặc tạo nháp. |
| Admin | `GET/PATCH/DELETE /api/skills/{id}` | Chi tiết, sửa nháp hoặc trạng thái, thu hồi và xóa mềm. |
| Admin | `GET /api/skills/{id}/usage`, `GET /api/skills/{id}/versions` | Xem ảnh hưởng và lịch sử. |
| Admin | `POST /api/skills/{id}/publish`, `/rollback`, `/restore` | Phát hành, quay lại hoặc phục hồi nháp. |
| Admin | API role và member hiện có | Bổ sung ID và luật gán, không cho một lần lưu prompt xóa nhầm luật skill. |
| Agent | `GET /api/agent/skills/manifest` | Danh mục và ánh xạ member của chính group đã xác thực. Hỗ trợ `ETag` và `If-None-Match`. |
| Agent | `GET /api/agent/skills/{id}/versions/{version}` | Trả đúng byte Markdown của bản được gán hiện tại. Kiểm quyền mỗi lượt, kể cả khi có ETag. |

Tách router `require_admin` và `require_trading_group`. Lấy group từ Bearer token, không nhận group tùy ý từ client. Token cũ hoặc sai nhận 401 theo cơ chế HTTP hiện có, nhóm disabled nhận 403. ID ngoài phạm vi và bản đã bị thay thế trả 404. Nếu agent nhận 404 trong lúc kéo, đọc lại manifest trước khi thử tiếp. Dùng HTTPS cùng máy chủ tin cậy với WSS, không chuyển Bearer token qua redirect hoặc URL do skill cung cấp.

### Tin đẩy và đối soát

Khi kết nối, agent mới báo hỗ trợ `skills-v1`. ACK của backend bổ sung phiên bản giao thức và revision hiện hành. Sự kiện mới dùng kênh riêng của group, tránh gửi lại toàn bộ cấu hình chứa khóa LLM khi chỉ sửa Markdown.

```json
{
  "kind": "event",
  "category": "config_update",
  "source": "server.trading_group_config",
  "title": "group_skills_changed",
  "payload": {"revision": 43, "min_skill_revision": 43, "reason": "skill_deleted"}
}
```

Agent nhận thông báo làm tín hiệu đối soát. Trạng thái cuối do manifest xác định. Dưới đây là dạng rút gọn của một phản hồi, các ID và hash thật phải có đủ độ dài.

```json
{
  "schema": 1,
  "group_id": "group-A",
  "revision": 43,
  "min_skill_revision": 43,
  "skills": [
    {"id": "s1", "slug": "event-impact", "version": 4, "sha256": "...",
     "description": "Kiểm tra nguồn và thời điểm của tin quan trọng.", "bytes": 820}
  ],
  "members": {"leader-A": ["s1"], "analyst-A": []}
}
```

1. Đối soát lúc kết nối, sau reconnect, khi nhận thông báo mới và định kỳ, đề xuất 5 phút có độ lệch ngẫu nhiên. Dùng [GET có điều kiện](https://www.rfc-editor.org/rfc/rfc9110.html#section-13.1.2) để nhận 304 nếu đã khớp. Khi vừa khởi động với cache rỗng phải tải danh sách đầy đủ. Chỉ dùng ETag của lần áp dụng thành công.
2. Một vòng đọc socket duy nhất chuyển tín hiệu vào hàng đợi discussion và thông báo vào bộ đồng bộ. Gộp các revision chờ bằng giá trị lớn nhất. Mỗi thông báo kèm mức thu hồi tối thiểu gần nhất, kể cả khi thay đổi mới nhất chỉ là cập nhật. Nếu mức tối thiểu vượt bản đã áp dụng, tạm khóa đọc skill của group cho tới khi xác minh quyền mới. Mỗi group chỉ chạy một lượt đồng bộ tại một thời điểm. Tránh hai lời gọi `recv()` tranh nhau.
3. Kiểm tra schema, group, revision, member, ID và kích thước. Bản đầy đủ có `skills: []` và ánh xạ member rỗng hợp lệ yêu cầu dọn sạch. Thiếu trường, JSON lỗi hoặc timeout là lỗi đồng bộ, tuyệt đối không hiểu thành xóa hết.
4. Chặn truy cập các quyền đã gỡ trước khi chờ tải bản mới. Với ID còn dùng chung, chỉ gỡ quyền của member bị ảnh hưởng. Nếu manifest tham chiếu member chưa có trong cấu hình thì yêu cầu đồng bộ roster, giữ chặn quyền chưa biết.
5. Chỉ tải bản thiếu hoặc thay đổi, xác minh kích thước và hash. Dựng bộ mới ở vùng tạm, kiểm tra lại revision trước khi đổi. Loại bản tải đến muộn nếu đã có revision cao hơn. Một bản lỗi không được làm sống lại quyền đã thu hồi. Thử lại với khoảng cách tăng dần, báo nguyên nhân ngắn gọn.
6. Đổi bộ dùng cho discussion mới sau khi xác minh. Bỏ tham chiếu đến nội dung cũ khi không còn người sử dụng. Tạo lại prompt và danh sách tool từ quyền mới, giữ session memory. Nếu member mất skill cuối thì bỏ `read_skill`.
7. Agent báo `target_revision`, `applied_revision`, trạng thái, mã lỗi rút gọn và thời điểm trong phần `skill_sync` tùy chọn của `GroupRuntime`. Dùng trạng thái của đúng phiên kết nối. UI chỉ báo đã đồng bộ khi revision áp dụng khớp revision hiện tại của backend. Lần gửi WebSocket thành công chỉ chứng minh đã gửi. Mất kết nối phải hiện offline và lần xác nhận gần nhất nếu còn dữ liệu.

### Khi đang có discussion

- **Cập nhật bình thường**. Một discussion dùng một bộ phiên bản cố định. Agent có thể tải trước trong lúc thảo luận. Khi kết thúc mới đổi phiên bản và xác nhận. Không trộn hai phiên bản cùng skill trong một kết luận.
- **Thu hồi**. Từ lúc server commit, từ chối tải mới. Khi agent biết có thu hồi, chặn ngay lần đọc tiếp theo và dừng lượt bị ảnh hưởng. Với group giao dịch đã chuyển sang giao thức mới, kiểm tra revision của discussion khi nhận quyết định và kiểm tra lại tại `trade_execution_service` trước khi gửi lệnh. Nếu revision thiếu, thấp hơn mức thu hồi hoặc cao hơn revision hiện hành thì từ chối, lưu lý do và yêu cầu đồng bộ. Kiểm tra cả lúc có quyết định đang xếp hàng. Lệnh đã gửi ra ngoài phải theo cơ chế quản lý lệnh hiện có.
- **Mất kết nối**. Ngừng bắt đầu lượt mới, vô hiệu hóa quyền cache của phiên đó. Kết nối lại phải đối soát trước khi nhận việc. Xóa skill không xóa lịch sử thảo luận hay sửa nội dung cũ. Hệ thống không cam kết xóa bản sao trên máy không còn do nó quản lý.

## 7. Giới hạn an toàn và chuyển đổi

Chỉ admin được phát hành. Nội dung được xem như hướng dẫn có phạm vi, không tự cấp thêm quyền tool, thay đổi cấu hình rủi ro hoặc truy cập bí mật. Xử lý Markdown như dữ liệu, chặn HTML thực thi và tải tài nguyên ngoài khi xem trước. Hiển thị diff trước khi phát hành. Giữ kiểm tra quyền trong code ngay cả khi prompt yêu cầu ngược lại. Tham khảo [OWASP về prompt injection](https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html).

1. **Kiểm kê**. Đối chiếu `BotRole.skills` với hai skill đóng gói sẵn và các skill riêng do người vận hành bổ sung. Tạo bản đầu từ nội dung đã biết. Gắn cờ tên thiếu để admin nhập thủ công. Không tự thu thập file từ máy agent.
2. **Chạy song song có kiểm soát**. Cập nhật backend, rồi cập nhật agent có hỗ trợ giao thức mới. Giữ danh sách tên cũ cho phiên cũ. Tách biệt group chưa nâng cấp, ghi rõ “Cần nâng cấp”, tránh báo đã thu hồi khi máy cũ chưa xác nhận. Chặn phát hành phụ thuộc đồng bộ cho những group chưa sẵn sàng hoặc tạm dừng các group đó trước khi chuyển đổi.
3. **Chuyển từng group**. Thử trước trên Analysis hoặc sandbox. Chỉ chuyển sang quản lý tập trung sau khi admin xác nhận danh mục đầy đủ. Khi đã chuyển, không tra cứu lại file đóng gói cùng tên, kể cả khi mất mạng hoặc skill đã bị xóa. Không xóa file của người dùng hoặc của image.
4. **Mở rộng khi cần**. Khi nhiều backend cùng giữ WebSocket, thay bộ điều phối trong bộ nhớ bằng outbox và kênh liên tiến trình. Đối soát định kỳ vẫn là lớp phục hồi nếu mất thông báo.

## 8. Tiêu chí nghiệm thu

| Kịch bản cần kiểm thử khi triển khai | Kết quả quan sát được |
| --- | --- |
| Lưu nháp, sau đó phát hành | Nháp không đẩy sự kiện. Phát hành chỉ đánh thức các nhóm chịu ảnh hưởng. |
| Hai member chung một skill, gỡ một người | Tải một lần. Chỉ người còn quyền đọc được. |
| Hai group cùng role, một Leader có luật riêng | Gán và loại trừ theo từng member đúng với phần xem trước. |
| Xóa skill cuối cùng | Mất quyền, gỡ nội dung đã quản lý, bỏ tool, giữ discussion và hiện xác nhận. |
| Agent offline qua nhiều phiên bản và một lần xóa | Khi kết nối chỉ kéo trạng thái cuối, không hồi sinh bản đã thu hồi. |
| Nhận revision 44, 42, 44 | Cài 44 một lần. Không tải lại hay hạ xuống 42. |
| Tải lỗi hoặc hash sai trong khi có thu hồi | Không áp dụng phần lỗi. Quyền cũ vẫn bị gỡ. Hiển thị lỗi, thử lại có giới hạn. |
| Restart với cache rỗng, thông báo thất lạc, bản rỗng hợp lệ và phản hồi thiếu trường | Chỉ danh sách đầy đủ hợp lệ mới được dùng để dọn cache. Tự đối soát dù tin đẩy bị mất. |
| Hai admin sửa đồng thời | Bản ghi cũ nhận 412. Không ghi đè âm thầm. |
| Thu hồi khi đang phân tích hoặc có yêu cầu thực thi chờ xử lý | Quyết định đã lỗi thời không được dùng để khởi tạo lệnh mới. |
| Token reset, group disabled, truy vấn chéo nhóm | Không tải được nội dung. Không lộ bí mật qua topology hoặc log. |
| Skill trùng tên file đóng gói và rollback | Gỡ bản đã quản lý không làm bản đóng gói xuất hiện lại. Rollback tạo phiên bản mới. |

### Kiểm tra thứ tự nhận tin

[Mô hình Python đi kèm](skill-sync-check.py) đặt một nhóm ở v3, phát hành v4 rồi xóa. Chạy `python3 docs/skill-sync-check.py` từ thư mục AITradingSystem. Mô hình đã duyệt đủ 720 hoán vị của sáu sự kiện, mỗi sự kiện được lặp hai lần. Các sự kiện gồm báo cập nhật, danh sách mới, nội dung đã kiểm chứng, báo thu hồi, danh sách rỗng và timeout. Sau khi biết có thu hồi, máy không cho đọc bản cũ. Sau khi nhận danh sách rỗng hợp lệ, không hoán vị nào cài lại v4. Ca riêng cho máy bỏ lỡ tin xóa cũng gỡ được v4 khi đối soát lại. Thử nghiệm chỉ kiểm tra logic một nhóm, một skill trong bộ nhớ. Việc mất điện, giao dịch cơ sở dữ liệu, WebSocket thật và đồng bộ nhiều skill cần các bài kiểm thử riêng ở giai đoạn triển khai.

**Thứ tự triển khai đề xuất**. Xây kho và API phiên bản trước. Tiếp theo là phân quyền, giao thức đồng bộ và kiểm tra thu hồi ở backend lẫn agent. Sau đó nối bộ chọn trên giao diện, trạng thái Topology và lịch sử discussion. Chỉ bật trên group giao dịch sau khi kiểm thử cả kết nối lại và thu hồi giữa lượt.
