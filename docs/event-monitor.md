# Event monitor cho Agent Trading Group

**Thiết kế đã triển khai · cập nhật 02/01/2027**

## 1. Mục tiêu

Trước đây khi agent chọn `MONITOR`, backend chỉ ghi log rồi bỏ qua. Không có gì theo dõi tiếp điều agent đang chờ.

Bây giờ agent chọn `MONITOR` kèm một **event monitor**: chờ điều gì, chờ đến khi nào, và sẽ làm gì khi điều đó xảy ra. Hệ thống theo dõi thay agent, rồi gửi kết quả về đúng nhóm để nhóm thảo luận tiếp.

Có hai loại điều kiện.

| Loại | Ai theo dõi | Ví dụ |
| --- | --- | --- |
| **Giá** (`price`) | Module Market Monitor trong backend | Nến 15m của BTC đóng trên 65.000 |
| **Tin tức** (`news`) | Analyzer | Fed công bố quyết định lãi suất |

Một event có thể chứa cả hai loại. Điều kiện nào xảy ra trước thì kết thúc event.

### Không làm trong bản đầu

- Lệnh chờ đặt sẵn trên sàn.
- Điều kiện theo chỉ báo (RSI, EMA, volume).
- Event monitor cho nhóm chỉ phân tích (`purpose = analysis`).
- Sàn MEXC và BingX.

## 2. Số liệu làm căn cứ

Các con số dưới đây đo ngày 01 và 02/01/2027 trên giá và tin thật.

### Giá

| Phép thử | Kết quả | Ảnh hưởng tới thiết kế |
| --- | --- | --- |
| Nhận nến 1m qua websocket của Bybit, OKX, Binance | Nến đóng sau 0,2 đến 1,9 giây là nhận được. 30/30 nến khớp REST | Dùng websocket làm nguồn chính, REST để bù nến thiếu |
| Địa chỉ cũ của Binance (`/stream`) | Nối được, 150 giây không gửi gì, không báo lỗi | Cần tự phát hiện kết nối im lặng. Dùng địa chỉ `/market/stream` |
| So 1.000 điều kiện trên 50 cặp coin | 0,07 ms | So khớp trong bộ nhớ, không cần Redis hay process riêng |
| Khi giá chạm mức cách 1 ATR, nến 15m có đóng vượt mức không | Chỉ 43% | Phải có hai kiểu `touch` và `close` |
| Báo "giá đã chạm" rồi để agent tự quyết | 4/85 lượt ra lệnh | Chỉ báo giá thì không đủ |
| Nến kích hoạt `close` đóng cách mức chờ bao xa (21 ngày, 4 coin) | Trung vị 0,33 ATR với nến của chính nhóm. 0,11 ATR với nến 1m trong nhóm 15m. `touch` gần 0 | Lời/lỗ của kế hoạch `close` phải tính tại giá sẽ vào, không phải tại mức chờ |
| Agent có sẵn kế hoạch, hỏi "còn đúng không" | 14/28 lượt ra lệnh | Điều kiện giá bắt buộc kèm kế hoạch |

ATR ở đây là ATR(14) của nến 15m. Thời gian để giá chạm tới mức chờ, tính trên 69 thời điểm:

| Mức chờ cách giá hiện tại | 15 phút | 1 giờ | 4 giờ | 12 giờ |
| --- | --- | --- | --- | --- |
| 0,5 ATR | 34% | 65% | 84% | 93% |
| 1 ATR | 10% | 36% | 64% | 81% |
| 2 ATR | 0% | 5% | 31% | 57% |

Mỗi nhóm nên được chờ bao nhiêu event cùng lúc? Mô phỏng trên 21 ngày nến 1m của BTC, ETH, SOL và XRP, mỗi event chờ 4 giờ ở mức cách 0,5 đến 1,5 ATR. Bảng ghi tỷ lệ event chạm được mức chờ:

| Số event tối đa mỗi nhóm | `MONITOR` mỗi 30 phút | Mỗi 60 phút | Mỗi 120 phút |
| --- | --- | --- | --- |
| 1, event mới thay event cũ | 21% | 33% | 43% |
| 2 | 27% | 39% | 54% |
| **3** | **37%** | **52%** | **63%** |
| 5 | 53% | 63% | 67% |
| Không giới hạn | 68% | 67% | 67% |

Chọn 3. Phần lớn lợi ích đã đạt được khi tín hiệu đến mỗi giờ, và trưởng nhóm vẫn nhìn hết được những gì nhóm đang chờ.

### Tin tức

Thử trên 124 bài thật từ 9 trang tin trong 4 ngày, với 12 điều kiện chờ. Có 20 bài đúng, được đánh dấu bằng tay. Bốn điều kiện cố ý không có bài nào đúng, chỉ có bài gần giống, ví dụ "Fed công bố lãi suất" trong khi tin chỉ có biên bản họp.

Kết quả của code thật, chạy trên cả 124 bài:

| | `arka-1.3-max` | `deepseek-v4.1-flash` |
| --- | --- | --- |
| Điều kiện có tin thật được tìm thấy | 8/8 | 8/8 |
| Điều kiện trống bị báo nhầm | 0/4 | 0/4 |
| Bài đúng được nhận ra | 18/20 | 17/20 |
| Bài bị báo dư | 2 | 1 |

Một event chỉ cần một bài đúng, nên hai dòng đầu là quan trọng nhất. Bài báo dư là bài tổng kết các vụ hack trong tháng, có nhắc lại đúng sự việc đang chờ.

| Phép thử | Kết quả | Ảnh hưởng tới thiết kế |
| --- | --- | --- |
| Chỉ dùng từ khóa | Đúng 20/20 nhưng báo nhầm 74 lần, cả 4 điều kiện trống đều bị kích hoạt | Không thay được LLM |
| Hỏi lại từng bài nghi khớp, có ghi nhóm chờ từ lúc nào | Loại được điều kiện trống mà DeepSeek báo nhầm (1/4 còn 0/4) | Giữ bước này, vì một lần báo nhầm làm event kết thúc trước khi tin thật đến |
| Gửi 25 bài một lượt | DeepSeek lỗi lặp lại ở 1 trong 5 lượt, mất 6 bài đúng. Chia đôi thì chạy được | Tối đa 12 bài một lượt. Lượt lỗi được chạy lại |
| Bộ lọc thường của analyzer trên 20 bài đúng | Bỏ 9 bài (arka) và 10 bài (DeepSeek) | Khớp tin đứng trước bộ lọc |

## 3. Vòng đời của một event

```
                     giá hoặc tin khớp, hết giờ
   agent tạo ──> waiting ───────────────> triggered ──> done
                    │                        │
                    │                        └─ gửi lại nếu nhóm offline
                    └──> cancelled
```

| Trạng thái | Ý nghĩa |
| --- | --- |
| `waiting` | Đang theo dõi |
| `triggered` | Đã có kết quả, đang gửi cho nhóm hoặc nhóm đang xử lý |
| `done` | Nhóm đã ra quyết định cuối |
| `cancelled` | Bị hủy trước khi có kết quả |

Các quy tắc:

1. **Event thuộc về discussion.** Mỗi discussion có tối đa một event đang mở, và database chặn bằng unique index trên `discussion_id`. Một nhóm có tối đa **3 event** đang mở. Muốn thêm thì agent phải chọn event nào bỏ đi.
2. **Chỉ kích hoạt một lần.** Mọi nơi đều đổi trạng thái với điều kiện event còn `waiting`. Hai analyzer cùng thấy một tin, hoặc giá và tin đến cùng lúc, thì chỉ bên đầu tiên thành công.
3. **Hết giờ cũng là một kết quả.** Nhóm được đánh thức, được phép vào lệnh hoặc kết thúc, nhưng không được chờ tiếp.
4. **Một discussion chờ tối đa hai lần.** Sau khi được đánh thức vì giá hoặc tin, nhóm có thể tạo thêm một event nữa. Lần thứ ba bị từ chối.

Vì sao gắn với discussion mà không gắn với nhóm: mỗi event chờ trả lời cho một tín hiệu cụ thể, với kế hoạch và báo cáo riêng. Nếu cả nhóm chỉ có một event thì tín hiệu mới sẽ xóa kế hoạch của tín hiệu cũ, dù hai việc không liên quan.

Event kết thúc sớm khi:

- Nhóm **mở vị thế**. Event chỉ chờ giá bị hủy, vì kế hoạch vào lệnh đó không còn áp dụng. Event có chờ tin vẫn giữ phần tin, vì tin có thể làm đổi cách xử lý vị thế.
- Agent chọn hủy bằng `cancel_monitors`. Nếu agent muốn thay event cũ mà event mới bị từ chối thì event cũ vẫn giữ nguyên.
- Nhóm bị tắt, bị xóa hoặc đổi sàn.
- Quản trị viên bấm **Stop waiting**.
- Giá chạm điều kiện không có `plan`. Nhóm không bị đánh thức, nhưng thấy kết quả ở lần thảo luận sau.

## 4. Nội dung event

Ví dụ: BTC đang ở 60.000, nhóm chạy khung 15m.

```json
{
  "action": "MONITOR",
  "reasoning": "...",
  "monitor": {
    "timeout_minutes": 240,
    "conditions": [
      {
        "kind": "price", "rule": "close", "timeframe": "15m",
        "side": "above", "price": 65000,
        "plan": {"action": "BUY", "entry": 65000, "stop_loss": 64200,
                 "take_profit": 67000, "confidence_pct": 68}
      },
      {
        "kind": "price", "rule": "touch", "side": "below", "price": 59000
      },
      {
        "kind": "news",
        "event": "The Federal Reserve announces its rate decision",
        "if_happens": "Cut: look for a long above 60500. Hike: look for a short."
      }
    ]
  }
}
```

### Điều kiện giá

- **`touch`**: high hoặc low của nến 1m chạm mức. Hợp với chờ giá hồi về.
- **`close`**: close của nến khung đã chọn vượt mức. Hợp với chờ phá vỡ. Khung cho phép là 1m, 5m, 15m, 30m, 1h, 4h, mặc định là khung của nhóm. Giá close của nến 15m chính là close của nến 1m cuối cùng trong nến đó, nên không cần thêm luồng dữ liệu.
- **Open** không có trong danh sách. Trên Bybit nó trùng với close của nến trước.
- Điều kiện **có `plan`**: khi khớp thì gọi trưởng nhóm dậy để xác nhận kế hoạch.
- Điều kiện **không có `plan`**: nghĩa là "nhận định đã sai". Khi khớp thì đóng event, báo cho nhóm ghi nhớ, và không gọi LLM.

### Điều kiện tin tức

- `event` là một câu mô tả sự việc **đã xảy ra** và kiểm chứng được trong một bài báo. "Có tin tốt cho BTC" bị từ chối vì quá chung.
- `if_happens` ghi trước cách đọc kết quả. Không bắt buộc số liệu cụ thể, vì giá sau tin thường khác hẳn lúc đặt event.

### Giới hạn

| Quy tắc | Giá trị | Lý do |
| --- | --- | --- |
| Số điều kiện | Tối đa 2 giá và 1 tin | Đủ cho hai phía và một sự kiện |
| Vị trí mức giá | `above` phải cao hơn giá hiện tại, `below` phải thấp hơn | Tránh kích hoạt ngay khi tạo |
| Khoảng cách tới điểm vào lệnh | Từ 0,5 ATR(14), tính tới giá sẽ vào thật. Kiểu `close` được cộng phần nến thường đóng vượt | Gần hơn thì nên vào lệnh luôn |
| Mức hủy không có `plan` | Không được nằm giữa giá hiện tại và mức vào lệnh | Nếu không, event bị hủy trước khi kịp vào |
| Chất lượng kế hoạch | Tin cậy từ 60%, lời/lỗ từ 1,2 | Cùng ngưỡng với lệnh mới hiện nay |
| Kế hoạch phá vỡ kiểu `close` | Lời/lỗ vẫn phải từ 1,2 khi vào lệnh ở cách mức chờ 0,33 ATR (nhân căn bậc hai của tỷ lệ khung nến) | Nếu không thì kế hoạch bị từ chối ngay lúc được đánh thức. Đã gặp khi chạy thử: 1,72 tại mức chờ, 0,84 tại giá thật |
| Trùng kế hoạch | Không nhận mức cách event khác cùng hướng dưới 0,25 ATR | Hai event cho cùng một ý tưởng chỉ tốn chỗ |
| Timeout mặc định | 16 nến của nhóm (4 giờ với khung 15m), trong khoảng 1 giờ đến 3 ngày | 64% mức cách 1 ATR được chạm trong 4 giờ |
| Timeout tối đa | 48 nến (12 giờ với khung 15m), trong khoảng 4 giờ đến 7 ngày. Có điều kiện tin thì ít nhất là 24 giờ | Kế hoạch giá cũ hơn thì không còn đáng tin |
| Ít nhất một điều kiện | Có `plan` hoặc thuộc loại tin | Chỉ có điều kiện hủy thì event vô nghĩa |

Agent kiểm tra trong tool và trả hết lỗi trong một lần, vì model chỉ có ba lượt thử. Thông báo nói rõ điều kiện nào dùng được. Sau ba lượt, event chạy với các điều kiện đúng. Nếu không còn điều kiện nào đáng chờ thì quyết định vẫn được ghi nhưng không có event, và phần lập luận nêu lý do. Backend kiểm tra lại các quy tắc về số lượng, số lần chờ và thời gian.

## 5. Thiết kế từng phần

### 5.1 Backend: lưu trữ và vòng đời

Bảng mới `event_monitors`:

| Cột | Nội dung |
| --- | --- |
| `id`, `group_id`, `discussion_id` | Event thuộc nhóm nào, sinh ra từ discussion nào |
| `round` | Lần chờ thứ mấy của discussion |
| `status` | `waiting`, `triggered`, `done`, `cancelled` |
| `exchange`, `symbol`, `interval`, `reference_price`, `atr` | Chép lại lúc tạo |
| `conditions` (JSONB) | Danh sách điều kiện, mỗi cái có ID riêng |
| `decision`, `context` (JSONB) | Quyết định và báo cáo của các thành viên lúc bắt đầu chờ |
| `created_at`, `expires_at` | Thời gian |
| `outcome`, `condition_id`, `outcome_data`, `triggered_at` | Kết quả: `price`, `news`, `timeout` hoặc `invalidated`, kèm nến hoặc bài báo |
| `sent_at`, `started_at`, `attempts` | Theo dõi việc gửi và số lần nhóm đã nhận |
| `finished_at`, `result_action`, `end_reason` | Kết thúc thế nào |

PostgreSQL giữ bản chính. Module monitor giữ một bản trong bộ nhớ để so khớp, cập nhật 30 giây một lần và ngay khi có event mới hoặc event đóng.

**Discussion được khôi phục là chính discussion cũ.** Quyết định mới, lệnh và các ý kiến mới được ghi tiếp vào cùng một dòng trong `trading_group_discussions`, sau một mốc "Discussion continues". Discussion đang chờ chưa có lệnh nào, nên quy tắc "mỗi discussion một lệnh" của database không bị ảnh hưởng. Cột mới `last_activity_at` giúp discussion vừa tiếp tục nổi lên đầu danh sách.

Gateway ([event_gateway.py](../../AITradingSystem-backend/app/api/websocket/event_gateway.py)):

- Nhận thêm trường `monitor` trong quyết định `MONITOR`. Trả ID và trạng thái event trong biên nhận. Event không hợp lệ thì quyết định vẫn được lưu, kèm lý do từ chối.
- Nhận khung mới `monitor_match` từ analyzer. Trading group không được gửi loại này, và analyzer chỉ được khớp điều kiện tin.
- Gửi khung `monitor_alert` tới nhóm **theo ID**. Hàm `dispatch` hiện tại chọn theo tên nhóm nên không dùng lại.

**Đánh thức đúng discussion.** Khung `monitor_alert` chỉ mang ID. Khi đến lượt, agent gọi `POST /api/agent/monitors/{id}/start` để lấy tín hiệu gốc, báo cáo cũ, kế hoạch và điều vừa xảy ra. Nhiều event xảy ra cùng lúc thì mỗi event có ID và dữ liệu riêng, được xử lý lần lượt nên không lẫn vào nhau. Agent khởi động lại giữa chừng cũng không mất gì, vì mọi thứ nằm trong database.

Gửi lại: event ở trạng thái `triggered` được gửi khi nhóm kết nối lại, và sau 15 phút nếu nhóm online mà chưa có quyết định. Quá 3 lần thì đóng event và ghi system log. Nhóm offline lâu hơn timeout tối đa (48 nến) thì event được đóng mà không đánh thức, vì kết quả đã quá cũ. Agent bỏ qua bản trùng theo ID.

API cho giao diện: `GET /api/event-monitors` và `POST /api/event-monitors/{id}/cancel`. Trước mỗi lượt thảo luận, agent đọc `GET /api/agent/monitors` để biết nhóm đang chờ gì, vừa kết thúc gì và được tạo thêm những gì.

### 5.2 Backend: Market Monitor

Module riêng `app/services/market_monitor/`, chạy như một tác vụ nền trong `app_lifespan`, tên "Market monitor".

```
 danh sách cặp cần theo dõi ──> kết nối từng sàn ──> nến 1m đã đóng ──> so điều kiện ──> kích hoạt
        (30 giây một lần)          (1 kết nối/sàn)                                          │
 đồng hồ timeout (5 giây một lần) ──────────────────────────────────────────────────────────┘
```

- **Cặp cần theo dõi**: các nhóm đang online, cộng với nhóm offline còn event `waiting`. Nhiều nhóm cùng cặp thì dùng chung một luồng.
- **Nguồn giá**: luồng công khai của thị trường thật, không cần API key. Agent cũng phân tích trên giá này. Giá demo của Binance lúc đo lệch tối đa 0,07%.
- **Nến đóng**: Bybit có `confirm`, OKX có `confirm = "1"`, Binance có `x`.
- **Nến đang chạy lúc tạo event**: chỉ xét close. High và low của nến đó có thể thuộc về thời điểm trước khi event tồn tại.
- **Khởi động lại hoặc mất kết nối**: tải nến 1m qua REST từ lúc tạo event đến hiện tại rồi so lại toàn bộ. Event còn `waiting` nghĩa là chưa từng kích hoạt, nên so lại từ đầu không gây trùng và không cần lưu "đã xem đến đâu".
- **Kết nối im lặng**: quá 130 giây không có nến đóng cho một cặp thì nối lại và báo lên graph.
- **Thứ tự**: nến đóng trước `expires_at` được xét trước, rồi mới xét timeout. Một nến chạm cả hai phía thì coi điều kiện hủy xảy ra trước.
- **Không chặn backend**: mọi thao tác database chạy bằng `asyncio.to_thread`.

### 5.3 Analyzer: khớp tin tức

Ba đặc điểm của analyzer buộc phải đặt bước khớp tin **trước** luồng phân tích:

1. Mỗi lượt quét chỉ phân tích tối đa 3 bài (`PROVIDER_NEWS_LIMIT=3`). Bài đang được chờ có thể nằm ngoài 3 bài đó.
2. Bộ lọc bỏ các bài "chuyện đã xảy ra". Nhưng kết quả mà nhóm chờ lại thường là chuyện vừa xảy ra. Trong phép thử, biên bản họp của Fed và số liệu dòng tiền ETF đều bị bỏ.
3. Tín hiệu được gửi cho các nhóm online theo symbol, không theo câu hỏi của từng nhóm.

Luồng mới trong mỗi lượt quét:

```
 tải danh sách bài ──> có event tin đang chờ? ── không ──> luồng hiện tại, không tốn thêm gì
                              │ có
                              v
   LLM so các bài mới với các điều kiện (tiêu đề + 600 ký tự, tối đa 12 bài một lượt)
                              v
   code kiểm tra câu trích có thật trong bài
                              v
   LLM đọc lại cả bài đó: việc này có xảy ra sau khi nhóm bắt đầu chờ không?
                              v
   gửi monitor_match về backend ──> luồng hiện tại
```

- **Trích dẫn phải có thật**: model phải chép nguyên một câu trong bài. Code không tìm thấy câu đó thì bỏ kết quả.
- **Lượt lỗi không được làm mất tin**: chia đôi rồi thử lại. Vẫn lỗi thì hỏi lại sau một phút và ở lượt quét sau.
- **Chỉ nhận tin mới**: bài phải đăng sau lúc tạo event, cho phép sớm hơn tối đa 30 phút, vì bài có thể đã đăng mà analyzer chưa kịp quét. Bài đã sinh ra chính discussion đó bị loại.
- **Không báo hai lần**: bài đã gửi cho nhóm dưới dạng kết quả monitor thì backend không gửi lại cho nhóm đó dưới dạng tín hiệu thường. Các nhóm khác vẫn nhận bình thường.
- **Lần chờ thứ hai cần tin mới hơn**: bài đã kết thúc lần chờ trước, và các bài đăng trước lúc đó, không được tính nữa.
- **Gửi ngay, không chờ phân tích**: nhóm nhận bài gốc và câu trích. Trưởng nhóm tự đọc theo cách đã ghi trong `if_happens`.
- **Alpaca** đẩy từng bài một nên việc so khớp cũng chạy theo từng bài. Analyzer nhớ 300 bài gần nhất, nên event mới vẫn được so với các bài vừa đến.
- **Danh sách điều kiện** được backend gửi khi analyzer kết nối và mỗi khi thay đổi, cùng kênh với danh sách nhóm hiện nay. Chỉ gửi ID, câu mô tả và thời gian, không gửi kế hoạch giao dịch.
- **Nội dung bài là dữ liệu, không phải mệnh lệnh.** Một bài giả chỉ có thể đánh thức nhóm, còn quyết định vẫn qua mọi bước kiểm tra lệnh.

**Giới hạn cần biết**: ba nguồn tin kiểu quét có chu kỳ 15 phút, nên tin có thể đến muộn tới 15 phút cộng thời gian xử lý. Muốn nhanh hơn thì dùng Alpaca (đẩy tức thời) hoặc rút ngắn chu kỳ nếu gói API cho phép. CoinDesk trả lỗi 401 khi không có API key.

Nếu không có analyzer nào online hỗ trợ tính năng này, backend báo cho agent và tool từ chối loại `news`. Nhờ vậy agent không chờ một thứ không ai theo dõi.

### 5.4 Agent Trading Group

**Tạo event.** Tool `submit_trade` nhận thêm trường `monitor` khi action là `MONITOR`. Chỉ hiện khi backend báo có hỗ trợ. `MONITOR` không kèm event vẫn hợp lệ, ví dụ để giữ vị thế đang mở.

**Nhận kết quả.** `monitor_alert` được xếp trước mọi tín hiệu thường, theo thứ tự đến. Nếu nhóm đang thảo luận tín hiệu khác thì xử lý ngay sau khi xong.

**Khôi phục discussion.** Agent không giữ cuộc thảo luận treo trong bộ nhớ, vì mỗi nhóm chỉ xử lý một việc một lúc. Khi có kết quả, chỉ **trưởng nhóm** chạy lại, với:

1. Tín hiệu gốc, báo cáo của các thành viên và lập luận cũ.
2. Kế hoạch đã đặt.
3. Điều vừa xảy ra: nến kích hoạt, bài báo kèm câu trích, hoặc "đã hết giờ".
4. Vị thế hiện tại và thời gian đã trôi qua.

Trưởng nhóm phải gọi `get_market_data` rồi chọn: vào lệnh theo giá mới, không vào, hoặc chờ thêm nếu còn lượt. Mọi ngưỡng kiểm tra lệnh giữ nguyên, nên giá đã chạy quá xa sẽ bị chặn bởi tỷ lệ lời/lỗ.

**Có tín hiệu mới trong lúc đang chờ.** Nhóm thảo luận như thường và nhìn thấy các event đang mở, ghi là M1 đến M3. Trưởng nhóm có thể giữ, hủy hoặc thêm event. Mở vị thế thì các event chỉ chờ giá tự kết thúc.

**Bộ đếm nhắc nhở 3/5/7.**

| Tình huống | Tính vào bộ đếm |
| --- | --- |
| Discussion đang chờ event | Chưa tính |
| Tín hiệu khác đến khi đang chờ, không vào lệnh và không tạo event | Một lần |
| Event kết thúc mà không vào lệnh | Một lần cho cả discussion |
| Event kết thúc bằng lệnh | Về 0 |
| Nhóm đang ở mức bắt buộc (7) | Không được tạo event |

Cách tính này không phạt việc chờ có kế hoạch, và agent cũng không thể dùng việc chờ để né mức bắt buộc.

### 5.5 Giao diện

- **Graph**: node **Market monitor** nối với Core router, giống Experiences. Hiện trạng thái từng sàn, số cặp, số event đang chờ và giờ nhận nến gần nhất. Bấm vào node để xem mọi event đang chờ. Đường nối sáng lên khi có kết quả gửi tới nhóm.
- **Discussion**: nhãn "Waiting" kèm thời gian còn lại, khung điều kiện và kế hoạch. Phần thảo luận tiếp theo nằm ngay trong discussion đó, sau mốc ghi lý do được đánh thức.
- **Trading groups → Discussions**: các event đang mở của nhóm và nút **Stop waiting**.

## 6. Tương thích và thứ tự cập nhật

Thứ tự: **backend, rồi agent và analyzer, cuối cùng frontend.**

| Trường hợp | Kết quả |
| --- | --- |
| Backend mới, agent cũ | `MONITOR` hoạt động như hiện nay |
| Agent mới, backend cũ | Không thấy cờ hỗ trợ nên tool không hiện trường `monitor` |
| Analyzer cũ | Không khai báo hỗ trợ nên loại `news` bị từ chối |

Migration `20270103_event_monitors` thêm bảng `event_monitors` và cột `last_activity_at`. Chạy `uv run alembic upgrade head` trong thư mục backend trước khi khởi động backend mới. Container tự chạy lệnh này.

## 7. Các bước triển khai và điều kiện hoàn thành

| Bước | Nội dung | Coi là xong khi |
| --- | --- | --- |
| 1. Nền tảng | Bảng, vòng đời, gateway, gửi và gửi lại, API | Hai nơi kích hoạt cùng lúc chỉ một bên thắng. Nhóm offline nhận được khi vào lại. Không gửi nhầm nhóm |
| 2. Market Monitor | Ba sàn, so khớp, timeout, bù nến | Phát lại nến quá khứ cho kết quả trùng với phép tính độc lập. Tắt backend giữa chừng không mất kích hoạt. Ngắt kết nối thì tự nối lại |
| 3. Agent | Tool, prompt, hàng đợi, khôi phục, bộ đếm | Mỗi dòng trong các bảng quy tắc ở mục 3, 4 và 5.4 có ít nhất một test |
| 4. Analyzer | Khớp tin, chạy lại lượt lỗi, chống trùng | Chạy lại bộ 124 bài ở mục 2 không kém kết quả đã đo |
| 5. Giao diện và tài liệu | Node, nhãn, nút hủy, trang hướng dẫn | Kiểm tra trên trình duyệt với dữ liệu thật |
| 6. Chạy thử toàn hệ thống | Tài khoản sandbox, model thật | Một lượt giá, một lượt tin và một lượt timeout đi hết từ tạo đến quyết định |

Cả sáu bước đã xong ngày 02/01/2027. Kết quả chạy thử với model `arka-1.3-max`, tài khoản sandbox Bybit và nến thật:

| Trường hợp | Điều đã xảy ra |
| --- | --- |
| Chạm giá rồi vào lệnh | Nến đóng lúc 09:02:00, nhóm được đánh thức lúc 09:02:01, lệnh `BUY` kèm cắt lỗ và chốt lời gửi lúc 09:02:17 và khớp. Tất cả nằm trong discussion cũ. Mức chờ được dời về sát giá trong database thử để không phải đợi |
| Chạm giá rồi bỏ | Nhóm hủy kế hoạch vì lời/lỗ chỉ còn 0,84. Từ đó có thêm quy tắc về giá sẽ vào thật ở mục 4 |
| Nhận định sai | Giá chạm mức hủy, event đóng, không gọi LLM |
| Tin tức | Bài công bố quyết định được khớp, bài dự đoán thì không. Nhóm nhận sau 3 giây. Nhóm không vào lệnh vì bài thử nằm ở địa chỉ giả nên không kiểm chứng được |
| Hết giờ | Nhóm được đánh thức, kể cả khi event hết hạn lúc backend đang tắt |
| Khởi động lại backend, agent và analyzer khi đang chờ | Không mất event nào |

So agent cũ và mới trên cùng 24 thời điểm thị trường trong quá khứ, nhóm ba agent, model `arka-1.3-max`:

| | Agent cũ | Agent mới |
| --- | --- | --- |
| Vào lệnh ngay | 1 | 1 |
| `MONITOR` có người theo dõi tiếp | 0 | 13 |
| `MONITOR` không có gì theo dõi | 9 | 2 |
| `NO_TRADE` | 14 | 8 |
| Kế hoạch chạm mức vào lệnh trong thời hạn | 0 | 7 |
| Token đầu vào mỗi discussion | 19.939 | 25.350 (+27%) |

Agent không bỏ lệnh ngay để chờ. Trong 13 event, 7 chạm mức vào lệnh, 4 hết giờ và 2 bị hủy vì nhận định sai. Số lệnh thật sẽ ít hơn 7, vì trưởng nhóm còn xác nhận lại: phép thử trước cho tỷ lệ 14/28. Phần token tính cho lượt thảo luận đầu, chưa gồm lượt được đánh thức (chỉ trưởng nhóm chạy).

### Theo dõi sau khi chạy thật

- Bao nhiêu event kết thúc vì giá, vì tin, vì hết giờ, vì bị hủy.
- Tỷ lệ vào lệnh sau khi được đánh thức. Mốc so sánh là 14/28 của phép thử.
- Lãi lỗ của lệnh từ event so với lệnh vào ngay.
- Thời gian từ lúc nến đóng đến lúc nhóm nhận được.

## 8. Những điều chưa chứng minh được

- **Lợi nhuận.** Phép thử 28 kế hoạch quá nhỏ, khoảng tin cậy còn chứa 0. Tính năng này giúp agent chờ có kỷ luật, chưa chắc giúp lãi hơn.
- **Việc hỏi lại có lọc được lệnh xấu không.** Trong phép thử, các kế hoạch bị hủy cũng không tệ hơn các kế hoạch được giữ.
- **Tỷ lệ vào lệnh sau tin tức.** Chưa đo được, vì cần dữ liệu tin và giá khớp nhau theo thời gian.
