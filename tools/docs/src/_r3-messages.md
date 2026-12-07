| ID | Kind | Code | English | Vietnamese | Raised by |
|---|---|---|---|---|---|
| MSG001 | forbidden | ACCOUNT_DISABLED | This account is disabled. Contact the dormitory office. | Tài khoản này đã bị khóa. Hãy liên hệ văn phòng ký túc xá. | PasswordService |
| MSG002 | conflict | ACCOUNT_ENTERED | The student already entered their bank account. | Sinh viên đã nhập tài khoản ngân hàng. | FinanceService |
| MSG003 | unauthorized | ACCOUNT_LOCKED | Too many failed attempts. Try again after  |  | SignInService |
| MSG004 | forbidden | ACCOUNT_REJECTED | Your student account was not verified:  |  | SignInService |
| MSG005 | conflict | ALLOCATION_ENDED | This student no longer holds the Bed. | Sinh viên này không còn giữ giường. | JdbcMoves |
| MSG006 | conflict | ALLOCATION_ENDED | One of you no longer holds the Bed. | Một trong hai bạn không còn giữ giường. | SwapService |
| MSG007 | badRequest | ALREADY_ACTIVE | An active account cannot go back to Invited. | Tài khoản đang hoạt động không thể quay lại trạng thái Đã mời. | AdminUserService |
| MSG008 | conflict | ALREADY_CHECKED_IN | You have already checked in. | Bạn đã nhận phòng rồi. | LateCheckInService |
| MSG009 | conflict | ALREADY_CHECKED_OUT | This student has already checked out. | Sinh viên này đã trả phòng. | CheckOutFurnitureService |
| MSG010 | conflict | ALREADY_DECIDED | Application  |  | ApplicationReviewService |
| MSG011 | conflict | ALREADY_DECIDED | This late check-in was already decided. | Yêu cầu nhận phòng muộn này đã được quyết định. | LateCheckInService |
| MSG012 | conflict | ALREADY_DECIDED | This erasure request has already been decided. | Yêu cầu xóa dữ liệu này đã được xử lý. | PrivacyService |
| MSG013 | conflict | ALREADY_DECIDED | This refund was already decided. | Khoản hoàn tiền này đã được quyết định. | FinanceService |
| MSG014 | conflict | ALREADY_DECIDED | This request was already decided. | Yêu cầu này đã được quyết định. | RoomChangeService |
| MSG015 | conflict | ALREADY_DECIDED | This swap is not waiting for a decision. | Yêu cầu hoán đổi này không chờ quyết định. | SwapService |
| MSG016 | conflict | ALREADY_FLAGGED | This report is already flagged. | Báo cáo này đã được gắn cờ cần xác minh. | CheckOutVerificationService |
| MSG017 | conflict | ALREADY_LOCKED | This account is already locked. | Tài khoản này đã bị khóa. | StudentAccountService |
| MSG018 | conflict | ALREADY_PAID | This Invoice is already paid. | Hóa đơn này đã được thanh toán. | PaymentClaimService |
| MSG019 | conflict | ALREADY_REMINDED | The student was reminded less than a day ago. | Sinh viên vừa được nhắc chưa đến một ngày trước. | FinanceService |
| MSG020 | conflict | ALREADY_RESOLVED | This item is already resolved. | Mục này đã được xử lý. | ReconciliationService |
| MSG021 | conflict | ALREADY_TERMINATED | This stay is already terminated. | Hợp đồng ở này đã bị chấm dứt. | TerminationService |
| MSG022 | conflict | ALREADY_VERIFIED | This report is already verified. | Báo cáo này đã được xác minh. | CheckOutVerificationService |
| MSG023 | conflict | ALREADY_VERIFIED | Your account is already verified. Ask a Manager to correct your details. | Tài khoản của bạn đã được xác minh. Hãy nhờ Quản lý sửa thông tin của bạn. | StudentVerificationService |
| MSG024 | conflict | AMOUNT_SHORT | The transfer is less than the Invoice. Return it, or wait for the rest. | Số tiền chuyển ít hơn hóa đơn. Hãy hoàn lại hoặc chờ sinh viên chuyển bù. | PaymentClaimService |
| MSG025 | conflict | APPLICATION_CHANGED | An application changed a moment ago. Reload the page and try again. | Một đơn vừa thay đổi. Hãy tải lại trang và thử lại. | JdbcApplications |
| MSG026 | conflict | ASSIGNED_TO_SOMEONE_ELSE | This request is assigned to  |  | MaintenanceDeskService |
| MSG027 | unavailable | ASSISTANT_BUSY | The assistant is answering many students. Try again in a minute. | Trợ lý đang trả lời nhiều sinh viên. Hãy thử lại sau một phút. | AssistantService |
| MSG028 | unavailable | ASSISTANT_INTERRUPTED | The answer was cut off. Ask again in a moment. | Câu trả lời bị gián đoạn. Bạn hãy hỏi lại sau giây lát. | OllamaAssistantModel |
| MSG029 | tooManyRequests | ASSISTANT_LIMIT | You have asked many questions in the last hour. Try again later. | Bạn đã hỏi nhiều câu trong một giờ qua. Hãy thử lại sau. | AssistantService |
| MSG030 | unavailable | ASSISTANT_NO_ANSWER | The assistant could not answer. Ask in other words. | Trợ lý chưa trả lời được. Hãy hỏi bằng cách khác. | AssistantService |
| MSG031 | badRequest | ASSISTANT_NO_QUESTION | End the conversation with your question. | Hãy kết thúc cuộc trò chuyện bằng câu hỏi của bạn. | AssistantService |
| MSG032 | unavailable | ASSISTANT_OFFLINE | The assistant is offline right now. Try again later. | Trợ lý đang offline. Hãy thử lại sau. | OllamaAssistantModel |
| MSG033 | badRequest | BAD_PAGE | Page must be 1 or more and page size between 1 and  |  | PageQuery |
| MSG034 | badRequest | BAD_PARAMETER | Choose 24h or 7d. | Hãy chọn 24 giờ hoặc 7 ngày. | ApplicationReviewService |
| MSG035 | badRequest | BAD_PARAMETER | Unknown status  |  | ApplicationReviewService |
| MSG036 | badRequest | BAD_PARAMETER | Choose a date range: 7d, 30d, 90d or all. | Hãy chọn khoảng thời gian: 7 ngày, 30 ngày, 90 ngày hoặc tất cả. | AuditTrailService |
| MSG037 | badRequest | BAD_PARAMETER | Choose a role: Student, Staff, Manager, Admin or System. | Hãy chọn vai trò: Sinh viên, Nhân viên, Quản lý, Quản trị viên hoặc Hệ thống. | AuditTrailService |
| MSG038 | badRequest | BAD_PARAMETER | Block  |  | StaffAccountService |
| MSG039 | badRequest | BAD_PARAMETER | Choose a status from the list. | Hãy chọn trạng thái trong danh sách. | StaffAccountService |
| MSG040 | badRequest | BAD_PARAMETER | Choose yes or no. | Hãy chọn có hoặc không. | StudentAccountService |
| MSG041 | badRequest | BAD_PARAMETER | Choose a verification status from the list. | Hãy chọn trạng thái xác minh trong danh sách. | StudentAccountService |
| MSG042 | badRequest | BAD_PARAMETER | Choose an enrollment status from the list. | Hãy chọn tình trạng học tập trong danh sách. | StudentAccountService |
| MSG043 | badRequest | BAD_PARAMETER | Choose Male or Female. | Hãy chọn Nam hoặc Nữ. | StudentAccountService |
| MSG044 | badRequest | BAD_PARAMETER | Choose a cohort from the list. | Hãy chọn khóa trong danh sách. | StudentAccountService |
| MSG045 | badRequest | BAD_PARAMETER | Choose New, Update, Unchanged or Error. | Hãy chọn Mới, Cập nhật, Không đổi hoặc Lỗi. | StudentImportService |
| MSG046 | badRequest | BAD_PARAMETER | Choose a Block. | Hãy chọn tòa. | InventoryService |
| MSG047 | badRequest | BAD_PARAMETER | Limit must be between 1 and  |  | NotificationService |
| MSG048 | conflict | BED_NOT_AVAILABLE | This Bed is not free for this request any more. Choose another one. | Giường này không còn trống cho yêu cầu này. Hãy chọn giường khác. | EscalationService |
| MSG049 | conflict | BED_NOT_AVAILABLE | No matching Bed is free for this request. | Không còn giường phù hợp còn trống cho yêu cầu này. | NextTermRequestsService |
| MSG050 | conflict | BED_TAKEN | This Bed was just taken. Choose another one. | Giường này vừa có người nhận. Hãy chọn giường khác. | JdbcMoves |
| MSG051 | conflict | BED_TAKEN | This Bed is no longer free. Ask Staff for another option. | Giường này không còn trống. Hãy nhờ nhân viên chọn phương án khác. | JdbcRound2Placements |
| MSG052 | conflict | BED_UNAVAILABLE | This Bed is no longer available. Ask Staff for another option. | Giường này không còn trống. Hãy hỏi nhân viên để chọn phương án khác. | JdbcRound2Placements |
| MSG053 | conflict | BEFORE_PAY_BY | Wait until the pay-by date  |  | NextTermFeeService |
| MSG054 | conflict | BLOCK_IN_USE | Students live in or are placed in Block  |  | AdminBuildingService |
| MSG055 | forbidden | BLOCK_OUT_OF_SCOPE | You do not have access to Block  |  | BlockScope |
| MSG056 | forbidden | BLOCK_OUT_OF_SCOPE | You do not have access to this Block. | Bạn không có quyền truy cập tòa này. | BlockScope |
| MSG057 | forbidden | BLOCK_OUT_OF_SCOPE | This Application belongs to a Block you do not manage. | Đơn này thuộc tòa bạn không phụ trách. | ApplicationReviewService |
| MSG058 | conflict | BLOCK_SUBMITTED | This Block is with the Manager; it cannot change now. | Tòa này đang chờ Quản lý duyệt nên chưa thể thay đổi. | AssignmentService |
| MSG059 | conflict | BLOCK_SUBMITTED | The only free Bed of that kind is in a Block  |  | AssignmentService |
| MSG060 | conflict | BLOCK_SUBMITTED | Block  |  | AssignmentService |
| MSG061 | conflict | CANNOT_CANCEL | This Application can no longer be cancelled here.  |  | ApplicationService |
| MSG062 | conflict | CHECK_IN_BLOCKED | Check-in is blocked:  |  | CheckInDesk |
| MSG063 | conflict | CHECK_IN_NOT_READY | You cannot receive the Room yet:  |  | StudentHandoverService |
| MSG064 | conflict | CHECK_IN_NOT_READY | The door code cannot be released yet. Try again later. | Chưa thể cấp mã cửa. Hãy thử lại sau. | StudentHandoverService |
| MSG065 | conflict | CHECK_OUT_NOT_OPEN | Check-out is not open yet. | Chưa mở trả phòng. | MyCheckOut |
| MSG066 | conflict | CHECK_OUT_NOT_OPEN | Check-out opens on  |  | MyCheckOut |
| MSG067 | conflict | CHECKLIST_ARCHIVED | This checklist is archived. | Danh mục kiểm tra này đã lưu trữ. | ChecklistService |
| MSG068 | conflict | CHECKLIST_ARCHIVED | This checklist is already archived. | Danh mục kiểm tra này đã được lưu trữ. | ChecklistService |
| MSG069 | conflict | CHECKLIST_IN_USE | This checklist has already been used in inspection schedules or runs and cannot be deleted. Archive it instead to preserve history. | Danh mục kiểm tra này đã được dùng trong lịch hoặc đợt kiểm tra nên không thể xóa. Hãy lưu trữ để giữ lại lịch sử. | ChecklistService |
| MSG070 | conflict | CHECKLIST_NOT_PUBLISHED | The checklist of this schedule is not published. | Danh mục kiểm tra của lịch này chưa được công bố. | InspectionScheduleService |
| MSG071 | conflict | CLAIM_WAITING | A Manager is checking your transfer. Cancel once it is confirmed or rejected. | Quản lý đang kiểm tra khoản chuyển của bạn. Hãy hủy sau khi khoản chuyển được xác nhận hoặc từ chối. | ApplicationService |
| MSG072 | conflict | CLAIM_WAITING | A payment of this student waits for a Manager. Confirm or reject it first. | Sinh viên này có một khoản thanh toán đang chờ ban quản lý. Hãy xác nhận hoặc từ chối trước. | NextTermFeeService |
| MSG073 | conflict | CLAIM_WAITING | You already said you transferred this Invoice. A Manager is checking it. | Bạn đã báo chuyển khoản cho hóa đơn này. Quản lý đang kiểm tra. | PaymentClaimService |
| MSG074 | conflict | CLAIMS_EXHAUSTED | Your transfer was not found too many times. Show the  |  | PaymentClaimService |
| MSG075 | conflict | CONFLICTS_LEFT | Resolve the  |  | AssignmentService |
| MSG076 | forbidden | CROSS_BLOCK | Only a Manager moves furniture to another Block. | Chỉ Quản lý mới được chuyển nội thất sang tòa khác. | FurnitureMoves |
| MSG077 | forbidden | CROSS_BLOCK | A move to another Block is decided by a Manager. | Việc chuyển sang tòa khác do Quản lý quyết định. | RoomChangeService |
| MSG078 | conflict | DEADLINE_PASSED | The deadline of this Invoice has passed. | Hóa đơn này đã quá hạn thanh toán. | PaymentClaimService |
| MSG079 | conflict | DECISIONS_NOT_OPEN | Requests are decided once filing closes on  |  | NextTermContext |
| MSG080 | conflict | DECLARATION_SUBMITTED | You have submitted your check-out declaration; it can no longer be changed. | Bạn đã nộp kê khai trả phòng; không thể thay đổi nữa. | MyCheckOut |
| MSG081 | conflict | DEMO_BASE_DATA_MISSING | The demo accounts of the base data are missing. Load the base data (db/seed) first. | Thiếu các tài khoản demo của dữ liệu nền. Hãy nạp dữ liệu nền (db/seed) trước. | DemoResetService |
| MSG082 | conflict | DEMO_JUMP_RUNNING | A jump is running. Wait for it to end, then try again. | Đang tua, chờ xong rồi thử lại. | DemoClockService |
| MSG083 | conflict | DEMO_RESET_RUNNING | A stage is being loaded. Wait for it to end, then try again. | Đang nạp giai đoạn, chờ xong rồi thử lại. | DemoClockService |
| MSG084 | conflict | DEMO_STAGE_NEEDED | Load stage A, B or C first: this file lists the people of the next Term. | Hãy nạp giai đoạn A, B hoặc C trước: tệp này liệt kê những người của học kỳ sau. | DemoResetService |
| MSG085 | conflict | DEMO_STAGE_NEEDED | Load stage A, B or C first: Block A has no open meter period. | Hãy nạp giai đoạn A, B hoặc C trước: Tòa A chưa có kỳ ghi chỉ số nào đang mở. | DemoResetService |
| MSG086 | conflict | DEMO_STAGE_NEEDED | Load stage A, B or C first: no door code of Block A must change. | Hãy nạp giai đoạn A, B hoặc C trước: Tòa A không có mã cửa nào cần đổi. | DemoResetService |
| MSG087 | conflict | DEMO_TOOLS_OFF | The demo tools are off on this server. | Công cụ demo đang tắt trên máy chủ này. | DemoAccountsService |
| MSG088 | conflict | DEVICE_IN_USE | This device still receives another account's notifications. Sign out of that account first. | Thiết bị này vẫn đang nhận thông báo của một tài khoản khác. Hãy đăng xuất tài khoản đó trước. | DeviceService |
| MSG089 | conflict | DOOR_CODE_NOT_READY | Your door code is not ready yet. | Mã cửa của bạn chưa sẵn sàng. | DoorCodeService |
| MSG090 | unavailable | DOOR_CODES_DISABLED | Door codes are not set up on this server yet. | Máy chủ này chưa được thiết lập mã cửa. | DoorCodeCipher |
| MSG091 | conflict | DRY_RUN | A dry run is a preview: it cannot be changed or submitted. | Lượt chạy thử chỉ để xem trước: không thể sửa hoặc chốt. | AssignmentService |
| MSG092 | badRequest | EMERGENCY_CONTACTS_FULL | You already have the most emergency contacts allowed. Edit or remove one first. | Bạn đã có số người liên hệ khẩn cấp tối đa. Hãy sửa hoặc xóa bớt một người trước. | StudentContactService |
| MSG093 | conflict | ERASURE_PENDING | Your erasure request is already waiting for a Manager. | Yêu cầu xóa dữ liệu của bạn đang chờ Quản lý xử lý. | PrivacyService |
| MSG094 | conflict | ESCALATION_HANDLED | This escalation was already handled. | Yêu cầu quá hạn này đã được xử lý. | EscalationService |
| MSG095 | conflict | FAMILY_DAY_ALREADY_REGISTERED | You have already registered guests for this Family Day. | Bạn đã đăng ký khách cho Ngày thăm thân này. | StudentFamilyDayService |
| MSG096 | conflict | FAMILY_DAY_CANCELLED_NO_STATS | This Family Day was cancelled, so it has no statistics. | Ngày thăm thân này đã bị hủy nên không có số liệu thống kê. | FamilyDayStatsService |
| MSG097 | conflict | FAMILY_DAY_ENDED | This Family Day is already cancelled or completed. | Ngày thăm thân này đã bị hủy hoặc đã kết thúc. | FamilyDayService |
| MSG098 | conflict | FAMILY_DAY_IN_THE_PAST | Registration must close and the first time slot must start in the future. Edit the dates first. | Thời điểm đóng đăng ký và khung giờ đầu tiên phải ở tương lai. Hãy sửa lại thời gian trước. | FamilyDayService |
| MSG099 | conflict | FAMILY_DAY_NO_OVERDUE_GUESTS | No guest is waiting for a reminder: nobody is inside after their time slot without a confirmation. | Không có khách nào cần nhắc: không ai còn ở lại quá giờ mà chưa được xác nhận. | VisitorDeskService |
| MSG100 | conflict | FAMILY_DAY_NOT_DRAFT | Only a Draft can be edited. Cancel this Family Day and create a new one instead. | Chỉ bản nháp mới sửa được. Hãy hủy Ngày thăm thân này và tạo một sự kiện mới. | FamilyDayService |
| MSG101 | conflict | FAMILY_DAY_NOT_DRAFT | This Family Day is already published. | Ngày thăm thân này đã được công bố. | FamilyDayService |
| MSG102 | conflict | FAMILY_DAY_NOT_OVER | The last time slot ends at  |  | FamilyDayService |
| MSG103 | conflict | FAMILY_DAY_NOT_PUBLISHED | Only a published Family Day can be closed. | Chỉ Ngày thăm thân đã công bố mới kết thúc được. | FamilyDayService |
| MSG104 | conflict | FAMILY_DAY_NOT_PUBLISHED | Only a published Family Day has guests inside. | Chỉ Ngày thăm thân đã công bố mới có khách bên trong. | VisitorDeskService |
| MSG105 | conflict | FAMILY_DAY_NOTHING_TO_CONFIRM | None of your guests is inside after their time slot, so there is nothing to confirm. | Không có người thân nào của bạn còn ở lại quá giờ nên không cần xác nhận. | StudentFamilyDayService |
| MSG106 | conflict | FAMILY_DAY_SLOT_STARTED | This time slot has already started. Choose a later one. | Khung giờ này đã bắt đầu. Hãy chọn khung giờ sau. | StudentFamilyDayService |
| MSG107 | conflict | FAMILY_DAY_SLOT_STARTED | Your time slot has already started, so the registration can no longer be cancelled. | Khung giờ của bạn đã bắt đầu nên không thể hủy đăng ký nữa. | StudentFamilyDayService |
| MSG108 | conflict | FAMILY_DAY_STARTED | Guests have already come in. Close the Family Day instead of cancelling it. | Đã có khách vào. Hãy kết thúc Ngày thăm thân thay vì hủy. | FamilyDayService |
| MSG109 | conflict | FEES_ISSUED | The next-Term fees are issued, so next-Term Beds are fixed. | Tiền phòng học kỳ sau đã được phát hành nên giường học kỳ sau đã cố định. | NextTermContext |
| MSG110 | badRequest | FILE_TOO_LARGE | The workbook is too large once unpacked. Keep only the list in it and upload it again. | Tệp quá lớn khi giải nén. Chỉ giữ lại danh sách trong tệp và tải lên lại. | SheetFile |
| MSG111 | conflict | FLAG_WINDOW_CLOSED | This report could be flagged until  |  | CheckOutVerificationService |
| MSG112 | forbidden | FORBIDDEN | You do not have permission to do this. | Bạn không có quyền thực hiện thao tác này. | BlockScope |
| MSG113 | conflict | FURNITURE_ITEM_FIXED | This request was created for this furniture item, which cannot change. | Yêu cầu này được tạo cho món nội thất này nên không thể đổi. | MaintenanceDeskService |
| MSG114 | conflict | FURNITURE_MISSING | The store of Block  |  | JdbcRoomClassChanges |
| MSG115 | conflict | GENDER_LOCKED | The gender cannot change while the student holds a Bed or a live Application. | Không thể đổi giới tính khi sinh viên đang giữ giường hoặc có đơn đăng ký đang xử lý. | StudentAccountService |
| MSG116 | forbidden | GOOGLE_ACCOUNT_MISMATCH | This account is linked to a different Google account. Contact the dormitory office. | Tài khoản này đã liên kết với một tài khoản Google khác. Hãy liên hệ văn phòng ký túc xá. | SignInService |
| MSG117 | forbidden | GOOGLE_DOMAIN_NOT_ALLOWED | Sign in with your @ |  | GoogleIdTokenVerifier |
| MSG118 | forbidden | GOOGLE_NOT_FOR_DEMO | This demo account signs in with its password, not with Google. | Tài khoản demo này đăng nhập bằng mật khẩu, không dùng Google. | SignInService |
| MSG119 | unavailable | GOOGLE_SIGN_IN_DISABLED | Google sign-in is not available right now. | Hiện chưa thể đăng nhập bằng Google. | GoogleCodeExchanger |
| MSG120 | unauthorized | GOOGLE_TOKEN_INVALID | Google sign-in failed. Try again. | Đăng nhập Google thất bại. Hãy thử lại. | GoogleCodeExchanger |
| MSG121 | unavailable | GOOGLE_UNAVAILABLE | Google sign-in is not working right now. Try again in a few minutes or use your email and password. | Đăng nhập Google đang gặp sự cố. Hãy thử lại sau vài phút hoặc dùng email và mật khẩu. | GoogleCodeExchanger |
| MSG122 | conflict | IMPORT_APPLIED | This file was already imported. | Tệp này đã được nhập. | StudentImportService |
| MSG123 | forbidden | INSPECTION_NOT_ASSIGNED | This inspection run is assigned to another staff member. | Đợt kiểm tra này đã được giao cho nhân viên khác. | InspectionRunStore |
| MSG124 | conflict | INVENTORY_FINAL | A final inventory cannot be cancelled. | Biên bản đã chốt không hủy được. | HandoverDeskService |
| MSG125 | conflict | INVENTORY_NOT_STARTED | Start the check-in inventory first. | Hãy bắt đầu kiểm kê nhận phòng trước. | StudentHandoverService |
| MSG126 | conflict | INVENTORY_STARTED | Your check-in inventory is already started. | Bạn đã bắt đầu kiểm kê nhận phòng rồi. | StudentHandoverService |
| MSG127 | conflict | INVENTORY_SUBMITTED | Your check-in inventory is already submitted. | Biên bản kiểm kê của bạn đã được nộp. | StudentHandoverService |
| MSG128 | conflict | INVITATION_CLOSED | This invitation is no longer open. | Lời mời này không còn hiệu lực. | ApplicationService |
| MSG129 | conflict | INVITATION_CLOSED | This swap invitation is no longer open. | Lời mời hoán đổi này không còn hiệu lực. | SwapService |
| MSG130 | badRequest | INVITE_PENDING | This user has not accepted the invitation yet. The account becomes Active when they set a password. | Người dùng chưa nhận lời mời. Tài khoản sẽ hoạt động khi họ đặt mật khẩu. | AdminUserService |
| MSG131 | conflict | INVOICE_NOT_PAYABLE | This Invoice cannot be paid: it is  |  | PaymentClaimService |
| MSG132 | conflict | INVOICE_PAYABLE | This transfer pays the Invoice: confirm it instead. | Khoản chuyển này đủ thanh toán hóa đơn: hãy xác nhận thay vì hoàn lại. | PaymentClaimService |
| MSG133 | conflict | ITEM_CLOSED | Some of this work was closed or moved meanwhile. Reload the list and try again. | Một số công việc vừa được đóng hoặc chuyển đi. Hãy tải lại danh sách rồi thử lại. | BlockStaffService |
| MSG134 | conflict | ITEM_CLOSED | This work is no longer open. | Công việc này không còn mở. | MaintenanceStaffWork |
| MSG135 | conflict | ITEM_DISPOSED | Item  |  | FurnitureMoves |
| MSG136 | conflict | LAST_ADMIN | At least one active Admin must remain. | Phải còn ít nhất một Quản trị viên đang hoạt động. | AdminUserService |
| MSG137 | conflict | LATE_ALREADY_SENT | You already sent a late report. | Bạn đã gửi báo cáo trễ rồi. | StudentHandoverService |
| MSG138 | conflict | LATE_CHECK_IN_OVER | The last day for a late check-in,  |  | LateCheckInService |
| MSG139 | conflict | LATE_NOT_ALLOWED | Only an inventory closed by its deadline takes a late report. | Chỉ biên bản đã chốt do quá hạn mới nhận báo cáo trễ. | StudentHandoverService |
| MSG140 | conflict | LATE_REQUEST_CLOSED | The check-in period has ended. Ask the dormitory desk about a late check-in. | Thời gian nhận phòng đã kết thúc. Hãy hỏi quầy ký túc xá về việc nhận phòng muộn. | LateCheckInService |
| MSG141 | conflict | LATE_REQUEST_EXISTS | This student already has a late check-in for this Term: one request per Term. | Sinh viên này đã có yêu cầu nhận phòng muộn trong học kỳ này: mỗi học kỳ chỉ một yêu cầu. | LateCheckInService |
| MSG142 | conflict | LATE_REQUEST_EXISTS | This student already has a late check-in waiting. | Sinh viên này đã có một yêu cầu nhận phòng muộn đang chờ. | LateCheckInService |
| MSG143 | conflict | LATE_REQUEST_EXISTS | You already asked for a late check-in this Term: one request per Term. | Bạn đã gửi yêu cầu nhận phòng muộn trong học kỳ này: mỗi học kỳ chỉ một yêu cầu. | LateCheckInService |
| MSG144 | conflict | LATE_REQUEST_EXISTS | You already asked for a late check-in this Term. | Bạn đã gửi yêu cầu nhận phòng muộn trong học kỳ này. | LateCheckInService |
| MSG145 | badRequest | LINK_INVALID | This link is invalid or has expired. Request a new one. | Liên kết không hợp lệ hoặc đã hết hạn. Hãy yêu cầu liên kết mới. | PasswordService |
| MSG146 | conflict | MAJOR_NEEDS_VISIT | An inventory with a major difference is checked in the Room with the student: set a visit. | Biên bản lệch lớn phải được kiểm tra tại phòng cùng sinh viên: hãy hẹn giờ xuống phòng. | HandoverDeskService |
| MSG147 | forbidden | MANAGER_DECIDES | A swap between Blocks is decided by a Manager. | Việc hoán đổi giữa các tòa do Quản lý quyết định. | SwapService |
| MSG148 | conflict | MOVE_CLOSED | This move is already  |  | FurnitureMoves |
| MSG149 | conflict | MOVE_PLANNED | Item  |  | FurnitureMoves |
| MSG150 | conflict | NEXT_TERM_BED_HELD | You still hold a Bed for the next Term: you move or stay, you do not check out. | Bạn vẫn giữ giường cho học kỳ sau: bạn chuyển phòng hoặc ở tiếp, không check-out. | MyCheckOut |
| MSG151 | conflict | NO_BANK_ACCOUNT | No bank account is configured for transfers yet. | Chưa cấu hình tài khoản ngân hàng nhận chuyển khoản. | StudentInvoiceService |
| MSG152 | conflict | NO_BED_LEFT | No free Bed of that kind is left. Choose another option or the waitlist. | Không còn giường trống loại này. Hãy chọn phương án khác hoặc đưa vào danh sách chờ. | AssignmentService |
| MSG153 | forbidden | NO_BLOCK | No Block is assigned to your account. Contact the administrator. | Tài khoản của bạn chưa được gán tòa nào. Hãy liên hệ quản trị viên. | BlockScope |
| MSG154 | conflict | NO_CHECK_IN_END | This Term has no check-in end yet. | Kỳ này chưa có ngày kết thúc nhận phòng. | LateCheckInService |
| MSG155 | conflict | NO_CHECK_OUT_READING | This check-out has no meter reading to correct. Record the furniture only. | Lần trả phòng này không có chỉ số đồng hồ để sửa. Chỉ ghi nhận đồ đạc. | JdbcBilling |
| MSG156 | conflict | NO_CLAIM_WAITING | No payment claim is waiting for this Invoice. | Hóa đơn này không có báo chuyển khoản nào đang chờ. | PaymentClaimService |
| MSG157 | conflict | NO_FREE_BED | No Bed is free in another Room for this student. | Không còn giường trống ở phòng khác cho sinh viên này. | EscalationService |
| MSG158 | conflict | NO_INVENTORY_NEEDED | You have no Room to receive with a check-in inventory. | Bạn không có phòng nào cần kiểm kê khi nhận. | StudentHandoverService |
| MSG159 | conflict | NO_LATE_REPORT | The student sent no late report. | Sinh viên chưa gửi báo cáo trễ. | HandoverDeskService |
| MSG160 | conflict | NO_NEXT_TERM_BED | Next-Term requests open when your Bed is kept for the next Term (the requests window). | Yêu cầu cho học kỳ sau mở khi giường của bạn được giữ cho học kỳ sau (thời gian gửi yêu cầu). | NextTermContext |
| MSG161 | conflict | NO_NEXT_TERM_BED | Your Bed for the next Term was released. | Giường của bạn cho học kỳ sau đã được trả lại. | RoomChangeService |
| MSG162 | conflict | NO_PRICE | Room  |  | RoomClassService |
| MSG163 | conflict | NO_PROFILE | This student has not sent their details yet. | Sinh viên này chưa gửi thông tin. | StudentAccountService |
| MSG164 | conflict | NO_PROPOSED_CODE | Room  |  | DoorCodeService |
| MSG165 | conflict | NO_REFUND_ACCOUNT | The student has not entered a bank account from the list yet. Remind them to enter it. | Sinh viên chưa nhập tài khoản ngân hàng từ danh sách. Hãy nhắc sinh viên nhập. | FinanceService |
| MSG166 | conflict | NO_ROOM_CLASS | Create an active Room Class first. | Hãy tạo một hạng phòng đang dùng trước. | AdminBuildingService |
| MSG167 | conflict | NO_ROOM_TYPE | Create an active Room Type first. | Hãy tạo một loại phòng đang dùng trước. | AdminBuildingService |
| MSG168 | forbidden | NO_STUDENT_RECORD | Your student record was not found. Contact the dormitory office. | Không tìm thấy hồ sơ sinh viên của bạn. Hãy liên hệ văn phòng ký túc xá. | EligibilityService |
| MSG169 | conflict | NO_TURNOVER | No Term is leaving now: the check-out window is not open. | Hiện không có học kỳ nào kết thúc: chưa mở đợt trả phòng. | CheckOutVerificationService |
| MSG170 | conflict | NO_WINDOW | This request is not part of a requests window. | Yêu cầu này không thuộc thời gian gửi yêu cầu nào. | NextTermContext |
| MSG171 | conflict | NOT_A_DEBTOR | This student owes nothing overdue. | Sinh viên này không còn khoản nợ quá hạn. | NextTermFeeService |
| MSG172 | conflict | NOT_ARCHIVED | Only an archived checklist can be restored. | Chỉ khôi phục được danh mục kiểm tra đã lưu trữ. | ChecklistService |
| MSG173 | badRequest | NOT_CHECKED_IN | This student has not checked in yet and cannot check out. | Sinh viên này chưa nhận phòng nên chưa thể trả phòng. | DeskService |
| MSG174 | conflict | NOT_CHECKED_IN | You can report a problem once you have checked in to your Room. | Bạn có thể báo sự cố sau khi đã nhận phòng. | MaintenanceService |
| MSG175 | conflict | NOT_CHECKED_OUT | This student has not checked out yet. | Sinh viên này chưa trả phòng. | CheckOutVerificationService |
| MSG176 | conflict | NOT_EDITABLE | This request can no longer be changed: filing has closed. | Yêu cầu này không thể thay đổi nữa: đã hết hạn gửi yêu cầu. | NextTermContext |
| MSG177 | conflict | NOT_EDITABLE | This request is decided or cancelled, so it can no longer be changed. | Yêu cầu này đã được quyết định hoặc đã hủy nên không thể thay đổi nữa. | RoomChangeService |
| MSG178 | conflict | NOT_EDITABLE | This swap is decided or closed, so it can no longer be cancelled. | Yêu cầu hoán đổi này đã được quyết định hoặc đã đóng nên không thể hủy nữa. | SwapService |
| MSG179 | conflict | NOT_ELIGIBLE | You cannot apply for  |  | ApplicationService |
| MSG180 | conflict | NOT_ENDED | This next-Term Bed can no longer be ended. | Không thể kết thúc giường học kỳ sau này nữa. | NextTermFeeService |
| MSG181 | conflict | NOT_FLAGGED | Flag the report before verifying it. | Hãy gắn cờ báo cáo trước khi xác minh. | CheckOutVerificationService |
| MSG182 | conflict | NOT_LOCKED | This account is not locked. | Tài khoản này không bị khóa. | StudentAccountService |
| MSG183 | conflict | NOT_NOT_PLACED | Only a Not-placed Application can move to Round 2. | Chỉ đơn "Chưa xếp được phòng" mới chuyển sang đợt 2 được. | ApplicationService |
| MSG184 | conflict | NOT_PAID | A receipt is available once the Invoice is paid. | Biên lai có sau khi hóa đơn được thanh toán. | StudentInvoiceService |
| MSG185 | conflict | NOT_PENDING | This account is not waiting for verification. | Tài khoản này không chờ xác minh. | StudentAccountService |
| MSG186 | forbidden | NOT_REFUND_APPROVER | This refund is decided by  |  | FinanceService |
| MSG187 | forbidden | NOT_REQUESTER | Only the Manager who sent this request can change it. | Chỉ Quản lý đã gửi đề nghị này mới sửa được. | TermRequestService |
| MSG188 | conflict | NOT_RESIDENT | You no longer live in this Room, so the request cannot be reopened. | Bạn không còn ở phòng này nên không thể mở lại yêu cầu. | MaintenanceService |
| MSG189 | conflict | NOT_RESIDENT | The student does not live in a Room now: there is nothing to move. | Sinh viên hiện không ở phòng nào: không có gì để chuyển. | EscalationService |
| MSG190 | conflict | NOT_RESOLVED | Mark the request resolved before you close it. | Hãy đánh dấu yêu cầu đã xử lý xong trước khi đóng. | MaintenanceDeskService |
| MSG191 | conflict | NOT_RESOLVED | You can confirm the fix once the request is resolved. | Bạn có thể xác nhận đã sửa xong khi yêu cầu được xử lý. | MaintenanceService |
| MSG192 | conflict | NOT_STARTED | Assign the request before you mark it resolved. | Hãy giao việc trước khi đánh dấu đã xử lý. | MaintenanceDeskService |
| MSG193 | conflict | NOT_SUBMITTED | Only a submitted application can be taken into review. | Chỉ đơn đã nộp mới có thể đưa vào xét duyệt. | ApplicationReviewService |
| MSG194 | conflict | NOT_SUBMITTED | Block  |  | AssignmentService |
| MSG195 | conflict | NOT_TO_REVIEW | Only a submitted inventory can be confirmed. | Chỉ biên bản đã nộp mới xác nhận được. | HandoverDeskService |
| MSG196 | conflict | NOT_TO_REVIEW | Only a submitted inventory can be checked in the Room. | Chỉ biên bản đã nộp mới hẹn kiểm tra tại phòng được. | HandoverDeskService |
| MSG197 | conflict | NOT_VERIFYING | Ask for a visit before recording what you find. | Hãy hẹn xuống phòng trước khi ghi nhận thực tế. | HandoverDeskService |
| MSG198 | conflict | NOT_WAITLISTED | Only an Application on the waitlist can be withdrawn. | Chỉ rút được đơn đang trong danh sách chờ. | Round2Service |
| MSG199 | forbidden | NOT_YOUR_REQUEST | Only the student who reported it can withdraw a request. | Chỉ sinh viên đã báo mới rút được yêu cầu. | MaintenanceService |
| MSG200 | conflict | NOTHING_TO_AGREE | Staff have not sent you the checked inventory yet. | Nhân viên chưa gửi biên bản đã kiểm cho bạn. | StudentHandoverService |
| MSG201 | conflict | NOTHING_TO_ASSIGN | No approved application of  |  | AssignmentService |
| MSG202 | badRequest |  | FILE_TYPE_NOT_ALLOWED |  | FileStore |
| MSG203 | notFound |  | This link has expired. Reload the page to get a new one. | Liên kết đã hết hạn. Hãy tải lại trang để lấy liên kết mới. | FileLinkController |
| MSG204 | notFound |  | This file does not exist. | Tệp này không tồn tại. | FileLinkController |
| MSG205 | badRequest |  | VALIDATION_FAILED |  | FieldErrors |
| MSG206 | notFound |  | Block  |  | BlockScope |
| MSG207 | notFound |  | This Application does not exist. | Đơn đăng ký này không tồn tại. | ApplicationReviewService |
| MSG208 | notFound |  | This Term does not exist. | Học kỳ này không tồn tại. | ApplicationReviewService |
| MSG209 | notFound |  | No Term is published yet. | Chưa có học kỳ nào được công bố. | ApplicationReviewService |
| MSG210 | notFound |  | This invitation does not exist or was already answered. | Lời mời này không tồn tại hoặc đã được trả lời. | ApplicationService |
| MSG211 | notFound |  | This offer does not exist. | Đề nghị này không tồn tại. | Round2Service |
| MSG212 | notFound |  | Your student record was not found. | Không tìm thấy hồ sơ sinh viên của bạn. | StudentApplicationQueries |
| MSG213 | notFound |  | This run does not exist. | Lượt xếp phòng này không tồn tại. | AssignmentQueries |
| MSG214 | notFound |  | This Application is not in the run. | Đơn này không có trong lượt xếp phòng. | AssignmentQueries |
| MSG215 | conflict |  | RENEWAL_REQUESTS_OPEN |  | AssignmentService |
| MSG216 | conflict |  | APPLICATIONS_OPEN |  | AssignmentService |
| MSG217 | conflict |  | NO_ROUND2 |  | AssignmentService |
| MSG218 | conflict |  | CONFLICTS_LEFT |  | AssignmentService |
| MSG219 | notFound |  | No Bed is allocated to this student. | Sinh viên này chưa được xếp giường. | CheckInDesk |
| MSG220 | conflict |  | ALREADY_CHECKED_IN |  | CheckInDesk |
| MSG221 | conflict |  | MANY_MATCHES |  | CheckInDesk |
| MSG222 | notFound |  | This Allocation does not exist. | Chỗ ở này không tồn tại. | CheckOutChargeStore |
| MSG223 | notFound |  | This Room does not exist. | Phòng này không tồn tại. | CheckOutVerificationService |
| MSG224 | notFound |  | You do not hold a Bed this Term. | Bạn chưa có giường trong học kỳ này. | DeskService |
| MSG225 | notFound |  | This student does not live in the Room. | Sinh viên này không ở trong phòng. | DeskService |
| MSG226 | notFound |  | This check-in inventory does not exist. | Biên bản kiểm kê này không tồn tại. | HandoverDeskService |
| MSG227 | notFound |  | This student has no Bed waiting for check-in. | Sinh viên này không có giường nào đang chờ nhận. | LateCheckInService |
| MSG228 | notFound |  | You do not hold a Bed waiting for check-in. | Bạn không có chỗ ở nào đang chờ nhận phòng. | LateCheckInService |
| MSG229 | notFound |  | This late check-in does not exist. | Yêu cầu nhận phòng muộn này không tồn tại. | LateCheckInService |
| MSG230 | notFound |  | This next-Term Bed does not exist. | Giường kỳ sau này không tồn tại. | NextTermFeeService |
| MSG231 | conflict |  | FEES_BLOCKED |  | NextTermFeeService |
| MSG232 | notFound |  | This Term has no requests window: it has no renewal milestones. | Học kỳ này không có thời gian gửi yêu cầu: học kỳ không có các mốc gia hạn. | NextTermFeeService |
| MSG233 | notFound |  | No Term has a requests window yet. | Chưa có học kỳ nào có thời gian gửi yêu cầu. | RenewalService |
| MSG234 | notFound |  | This photo does not exist. | Ảnh này không tồn tại. | StudentHandoverService |
| MSG235 | notFound |  | You have no inventory. | Bạn không có biên bản kiểm kê nào. | StudentHandoverService |
| MSG236 | notFound |  | This student does not live in the dormitory. | Sinh viên này không ở ký túc xá. | TerminationService |
| MSG237 | notFound |  | This termination does not exist. | Việc chấm dứt hợp đồng ở này không tồn tại. | TerminationService |
| MSG238 | notFound |  | This user does not exist. | Người dùng này không tồn tại. | AdminUserService |
| MSG239 | badRequest |  | BAD_PARAMETER |  | AdminUserService |
| MSG240 | notFound |  | This staff member does not exist. | Nhân viên này không tồn tại. | BlockStaffService |
| MSG241 | badRequest |  | WEAK_PASSWORD |  | PasswordPolicy |
| MSG242 | notFound |  | This erasure request does not exist. | Yêu cầu xóa dữ liệu này không tồn tại. | PrivacyService |
| MSG243 | notFound |  | This reconciliation does not exist. | Lần đối soát này không tồn tại. | ReconciliationService |
| MSG244 | unauthorized |  | INVALID_CREDENTIALS |  | SignInService |
| MSG245 | conflict |  | NOT_INVITED |  | StaffAccountService |
| MSG246 | notFound |  | This student does not exist. | Sinh viên này không tồn tại. | StudentAccountService |
| MSG247 | notFound |  | This emergency contact does not exist. | Người liên hệ khẩn cấp này không tồn tại. | StudentContactService |
| MSG248 | notFound |  | This import does not exist. | Lần nhập này không tồn tại. | StudentImportService |
| MSG249 | notFound |  | This refund does not exist. | Khoản hoàn tiền này không tồn tại. | FinanceService |
| MSG250 | conflict |  | READINGS_MISSING |  | MeterService |
| MSG251 | notFound |  | Room  |  | MeterService |
| MSG252 | notFound |  | This period does not exist. | Kỳ chỉ số này không tồn tại. | MeterService |
| MSG253 | notFound |  | This Invoice does not exist. | Hóa đơn này không tồn tại. | PaymentClaimService |
| MSG254 | notFound |  | No receipt is attached to this Payment. | Khoản thanh toán này không có biên lai. | PaymentDeskService |
| MSG255 | notFound |  | This Block does not exist. | Tòa này không tồn tại. | AdminBuildingService |
| MSG256 | notFound |  | Floor  |  | AdminBuildingService |
| MSG257 | notFound |  | This furniture type does not exist. | Loại nội thất này không tồn tại. | AdminFurnitureService |
| MSG258 | notFound |  | This Room Class does not exist. | Hạng phòng này không tồn tại. | AdminFurnitureService |
| MSG259 | notFound |  | This move does not exist. | Lần chuyển này không tồn tại. | FurnitureMoves |
| MSG260 | conflict |  | ROOM_RETIRED |  | FurnitureMoves |
| MSG261 | notFound |  | This furniture item does not exist. | Món nội thất này không tồn tại. | FurnitureService |
| MSG262 | notFound |  | This checklist does not exist. | Danh mục kiểm tra này không tồn tại. | ChecklistService |
| MSG263 | notFound |  | This inspection run does not exist. | Lượt kiểm tra này không tồn tại. | InspectionRunStore |
| MSG264 | notFound |  | This inspection schedule does not exist. | Lịch kiểm tra này không tồn tại. | InspectionScheduleService |
| MSG265 | notFound |  | This Maintenance Request does not exist. | Yêu cầu bảo trì này không tồn tại. | JdbcMaintenanceRequests |
| MSG266 | notFound |  | This notification does not exist. | Thông báo này không tồn tại. | AnnouncementService |
| MSG267 | notFound |  | This announcement does not exist. | Thông báo này không tồn tại. | AnnouncementService |
| MSG268 | notFound |  | This notification template does not exist. | Mẫu thông báo này không tồn tại. | NotificationTemplateService |
| MSG269 | notFound |  | There is no export called  |  | ExportService |
| MSG270 | notFound |  | This escalation does not exist. | Yêu cầu quá hạn này không tồn tại. | EscalationService |
| MSG271 | notFound |  | No requests window is open. | Không có thời gian gửi yêu cầu nào đang mở. | NextTermRequestsService |
| MSG272 | conflict |  | ALREADY_FILED |  | RoomChangeService |
| MSG273 | notFound |  | This Room-Change Request does not exist. | Yêu cầu đổi phòng này không tồn tại. | RoomChangeService |
| MSG274 | conflict |  | ALLOCATION_ENDED |  | RoomChangeService |
| MSG275 | notFound |  | This routing rule does not exist. | Quy tắc phân công này không tồn tại. | RoutingService |
| MSG276 | notFound |  | This swap does not exist. | Yêu cầu hoán đổi này không tồn tại. | SwapService |
| MSG277 | notFound |  | This Room Type does not exist. | Loại phòng này không tồn tại. | AdminCatalogService |
| MSG278 | notFound |  | This settings group does not exist. | Nhóm thiết lập này không tồn tại. | AdminSettingsService |
| MSG279 | notFound |  | This demo file does not exist. | Không có tệp demo này. | DemoResetService |
| MSG280 | conflict |  | REQUEST_LOCKED |  | TermRequestService |
| MSG281 | conflict |  | REQUEST_NOT_BUILDABLE |  | TermRequestService |
| MSG282 | conflict |  | TERM_REQUEST_OPEN |  | TermRequestService |
| MSG283 | notFound |  | This registration-period request does not exist. | Đề nghị mở đợt đăng ký này không tồn tại. | TermRequestService |
| MSG284 | notFound |  | This wizard step does not exist. | Bước này không tồn tại. | TermWizardService |
| MSG285 | notFound |  | This registration does not exist. | Đăng ký này không tồn tại. | FamilyDayService |
| MSG286 | notFound |  | This Family Day does not exist. | Ngày thăm thân này không tồn tại. | FamilyDays |
| MSG287 | notFound |  | This  |  | FamilyDays |
| MSG288 | notFound |  | You have no registration for this Family Day. | Bạn chưa đăng ký khách cho Ngày thăm thân này. | StudentFamilyDayService |
| MSG289 | notFound |  | This guest does not exist. | Khách này không tồn tại. | VisitorDeskService |
| MSG290 | conflict | OFFER_CLOSED | This offer is no longer open. | Đề nghị này không còn hiệu lực. | Round2Service |
| MSG291 | conflict | OVERDUE_INVOICE | Pay your overdue Invoice before you ask for a room change. | Hãy thanh toán hóa đơn quá hạn trước khi yêu cầu đổi phòng. | RoomChangeService |
| MSG292 | conflict | OVERDUE_INVOICE | Pay your overdue Invoice before you ask for a swap. | Hãy thanh toán hóa đơn quá hạn trước khi yêu cầu hoán đổi. | SwapService |
| MSG293 | badRequest | OWN_ACCOUNT | You cannot remove your own Admin access or disable your own account. | Bạn không thể tự gỡ quyền Quản trị viên hoặc khóa tài khoản của chính mình. | AdminUserService |
| MSG294 | conflict | PASSWORD_ALREADY_SET | This account already has a password. Use Change password instead. | Tài khoản này đã có mật khẩu. Hãy dùng Đổi mật khẩu. | PasswordService |
| MSG295 | forbidden | PASSWORD_REQUIRED | Set a CampusStay password before you continue. | Hãy đặt mật khẩu CampusStay trước khi tiếp tục. | AccountSetupGate |
| MSG296 | conflict | PERIOD_CLOSED | This period is closed: its Invoices are issued. | Kỳ chỉ số đã đóng: hóa đơn đã được phát hành. | MeterService |
| MSG297 | conflict | PERIOD_NOT_ENDED | This month has not ended yet. Close it from the first day of next month. | Tháng này chưa kết thúc. Hãy đóng kỳ từ ngày đầu tiên của tháng sau. | MeterService |
| MSG298 | conflict | PRICES_LOCKED | Invoices of this Term exist, so its prices, Deposit and Utility Deposit can no longer change. | Học kỳ này đã có hóa đơn nên không thể đổi giá, tiền đặt cọc và tiền đặt cọc điện nước nữa. | TermWizardService |
| MSG299 | forbidden | PROFILE_REQUIRED | Send your student details before you continue. | Hãy gửi thông tin sinh viên của bạn trước khi tiếp tục. | AccountSetupGate |
| MSG300 | conflict | READING_MISSING | Enter the reading before you confirm it. | Hãy nhập chỉ số trước khi xác nhận. | MeterService |
| MSG301 | conflict | READINGS_TO_CHECK | Confirm the  |  | MeterService |
| MSG302 | conflict | REFUND_CLOSED | This refund no longer waits for a transfer. | Khoản hoàn tiền này không còn chờ chuyển khoản. | FinanceService |
| MSG303 | conflict | REFUND_NOT_APPROVED | Only an approved refund can be marked paid. | Chỉ khoản hoàn tiền đã được duyệt mới có thể đánh dấu đã chuyển. | FinanceService |
| MSG304 | conflict | REFUND_ON_HOLD | A payment claim of this student waits for a decision.  |  | FinanceService |
| MSG305 | conflict | REFUND_ON_HOLD | This refund is paid from  |  | FinanceService |
| MSG306 | conflict | REFUND_SAME_PERSON | The Manager who decided a refund may not pay it. Ask  |  | FinanceService |
| MSG307 | conflict | REGISTRATION_CANCELLED | This registration is already cancelled. | Đăng ký này đã bị hủy. | Registrations |
| MSG308 | conflict | REGISTRATION_CLOSED | No Term is open for registration now. | Hiện không có học kỳ nào đang mở đăng ký. | ApplicationService |
| MSG309 | conflict | REGISTRATION_CLOSED | Registration for  |  | ApplicationService |
| MSG310 | conflict | REGISTRATION_IN_USE | A guest of this registration has already come in, so it cannot be cancelled. | Đã có khách của đăng ký này vào nên không thể hủy. | Registrations |
| MSG311 | conflict | RENEWAL_FILING | Continuing residents can still file next-Term requests |  | AssignmentService |
| MSG312 | conflict | REQUEST_CLOSED | This request is no longer open. | Yêu cầu này không còn mở. | JdbcMaintenanceRequests |
| MSG313 | conflict | REQUEST_CLOSED | This request is closed and cannot change. | Yêu cầu đã đóng và không thể thay đổi. | MaintenanceDeskService |
| MSG314 | conflict | REQUEST_CLOSED | This request is closed: only internal notes can be added. | Yêu cầu này đã đóng: chỉ có thể thêm ghi chú nội bộ. | MaintenanceDeskService |
| MSG315 | conflict | REQUEST_CLOSED | This request is closed. | Đề nghị này đã đóng. | TermRequestService |
| MSG316 | conflict | REQUEST_NOT_SUBMITTED | Only a submitted request can be taken in progress. | Chỉ đề nghị đã gửi mới có thể chuyển sang đang xử lý. | TermRequestService |
| MSG317 | conflict | REQUEST_STARTED | Work on this request has started, so it can no longer be withdrawn. | Yêu cầu đã bắt đầu được xử lý nên không rút được nữa. | MaintenanceService |
| MSG318 | conflict | REQUESTS_CLOSED | Next-Term requests for  |  | NextTermContext |
| MSG319 | conflict | RESERVED_FOR_NEW_STUDENTS | The free Beds of this kind are kept for new students. | Các giường trống loại này được giữ cho sinh viên mới. | RoomChangeService |
| MSG320 | conflict | ROOM_ALREADY_OUT_OF_SERVICE | Room  |  | InventoryService |
| MSG321 | conflict | ROOM_ALREADY_RECORDED | Staff already recorded this Room. | Nhân viên đã ghi nhận phòng này. | CheckOutVerificationService |
| MSG322 | conflict | ROOM_CLASS_LOCKED | Beds of Room  |  | RoomClassService |
| MSG323 | conflict | ROOM_DONE | This Room is already  |  | InspectionRunService |
| MSG324 | conflict | ROOM_DONE | This Room is already inspected. | Phòng này đã được kiểm tra. | InspectionRunService |
| MSG325 | conflict | ROOM_IN_SERVICE | Room  |  | InventoryService |
| MSG326 | conflict | ROOM_OCCUPIED | Move the  |  | InventoryService |
| MSG327 | conflict | ROOM_OPEN | This Room is still open. | Phòng này vẫn đang mở. | InspectionRunService |
| MSG328 | conflict | ROOM_PROMISED | Beds of Room  |  | InventoryService |
| MSG329 | conflict | ROOM_TYPE_IN_USE | Rooms of this type have active Allocations, so the number of Beds cannot change. | Phòng loại này đang có người ở nên không thể đổi số giường. | AdminCatalogService |
| MSG330 | tooManyRequests | ROOMMATE_CHECKS_EXHAUSTED | You have used all roommate code checks for this Term. Choose Match me automatically. | Bạn đã dùng hết lượt kiểm tra mã bạn cùng phòng của học kỳ này. Hãy chọn Tự động ghép. | ApplicationService |
| MSG331 | conflict | ROUND_NOT_CLOSED | Round  |  | AssignmentService |
| MSG332 | conflict | ROUND_NOT_COMMITTED | Commit every Block of  |  | RoundPublication |
| MSG333 | conflict | ROUND_NOT_RUN | Run and commit the assignment of Round  |  | RoundPublication |
| MSG334 | conflict | ROUND_PUBLISHED | Round  |  | AssignmentService |
| MSG335 | conflict | ROUND1_NOT_PUBLISHED | Publish Round 1 of  |  | AssignmentService |
| MSG336 | conflict | ROUND2_CLOSED | Round 2 registration of  |  | Round2Service |
| MSG337 | conflict | ROUND2_MILESTONES_MISSING | Set the Round 2 milestones of  |  | AssignmentService |
| MSG338 | badRequest | RULE_REQUIRED | The refund of a rejected Application cannot be switched off. Change its percent instead. | Không thể tắt quy định hoàn tiền khi đơn đăng ký bị từ chối. Hãy đổi tỷ lệ hoàn tiền thay vì tắt. | AdminPolicyService |
| MSG339 | conflict | RULES_FIXED | A published Term keeps the rules it opened with. | Học kỳ đã công bố giữ nguyên các quy định lúc mở. | TermWizardService |
| MSG340 | conflict | RUN_CLOSED | This run is  |  | AssignmentService |
| MSG341 | conflict | RUN_PARTLY_COMMITTED | Blocks of  |  | AssignmentService |
| MSG342 | conflict | RUN_SUBMITTED | This inspection run is already submitted. | Lượt kiểm tra này đã được nộp. | InspectionRunStore |
| MSG343 | conflict | SAME_LOCATION | Item  |  | FurnitureMoves |
| MSG344 | conflict | SAME_ROOM | This Bed is in the student's own Room. Choose a Bed in another Room. | Giường này ở ngay phòng hiện tại của sinh viên. Hãy chọn giường ở phòng khác. | RoomChangeService |
| MSG345 | forbidden | STAFF_ASSIGN_SELF_ONLY | Staff take a request for themselves only. A Manager assigns it to someone else. | Nhân viên chỉ được tự nhận yêu cầu cho mình. Quản lý mới được giao cho người khác. | MaintenanceDeskService |
| MSG346 | conflict | SUBMIT_NOT_CONFIRMED | Some Rooms are not finished. Confirm to send the results anyway. | Một số phòng chưa kiểm tra xong. Hãy xác nhận để vẫn gửi kết quả. | InspectionRunService |
| MSG347 | conflict | SWAP_CHECKS_FAILED | The swap does not pass the rule check any more. | Yêu cầu hoán đổi không còn đáp ứng điều kiện. | SwapService |
| MSG348 | conflict | TERM_ALREADY_PUBLISHED | This Term is already published. | Học kỳ này đã được công bố. | TermWizardService |
| MSG349 | conflict | TERM_CLOSED | This Term has ended and can no longer be changed. | Học kỳ này đã kết thúc và không thể thay đổi. | TermWizardService |
| MSG350 | conflict | TERM_EXISTS | A Term named  |  | TermRequestService |
| MSG351 | conflict | TERM_OVERLAP | The stay dates overlap  |  | TermWizardService |
| MSG352 | conflict | TERM_STARTED | The stay of  |  | RoomClassService |
| MSG353 | conflict | TERMINATION_CLOSED | This termination is already closed. | Việc chấm dứt hợp đồng ở này đã kết thúc. | TerminationService |
| MSG354 | conflict | TERMINATION_OPEN | This stay is being terminated. Cancel the termination before moving the student. | Chỗ ở này đang bị chấm dứt. Hãy hủy việc chấm dứt trước khi chuyển sinh viên. | JdbcMoves |
| MSG355 | conflict | TERMINATION_OVERDUE | This termination is overdue: the next-Term Bed was  |  | TerminationService |
| MSG356 | tooManyRequests | TOO_MANY_ATTEMPTS | Too many attempts from this device. Wait a few minutes and try again. | Thiết bị này đã thử quá nhiều lần. Hãy đợi vài phút rồi thử lại. | AuthRateLimiter |
| MSG357 | conflict | TRANSFER_RECORDED | This transfer is already recorded. | Khoản chuyển này đã được ghi nhận. | PaymentClaimService |
| MSG358 | conflict | TYPE_REQUIRED | A Room Class requires  |  | AdminFurnitureService |
| MSG359 | unauthorized | UNAUTHENTICATED | Your session has ended. Sign in again. | Phiên đăng nhập đã kết thúc. Hãy đăng nhập lại. | CurrentUser |
| MSG360 | conflict | UTILITY_OVERDUE | Pay your overdue Utility Invoice first, then the next-Term fee. | Hãy thanh toán hóa đơn điện nước quá hạn trước, sau đó mới đến tiền phòng học kỳ sau. | PaymentClaimService |
| MSG361 | badRequest | VALIDATION_FAILED | Google sign-in could not start. Try again. | Không thể bắt đầu đăng nhập Google. Hãy thử lại. | AuthController |
| MSG362 | badRequest | VALIDATION_FAILED | Some fields are not valid. Check the highlighted fields. | Một số trường chưa hợp lệ. Hãy kiểm tra các trường được đánh dấu. | FieldErrors |
| MSG363 | conflict | VERIFY_LIMIT_PASSED | The verification limit passed on  |  | CheckOutVerificationService |
| MSG364 | conflict | VISITOR_ALREADY_IN | This guest is already checked in. | Khách này đã vào rồi. | VisitorDeskService |
| MSG365 | conflict | VISITOR_NOT_INSIDE | This guest is not checked in. | Khách này chưa vào. | VisitorDeskService |
| MSG366 | conflict | VISITOR_SAFETY_NOT_CONFIRMED | The student has not confirmed yet that this guest is safe. Send a reminder and check the guest |  | VisitorDeskService |
| MSG367 | badRequest | WEAK_PASSWORD | The password must not contain your email name. | Mật khẩu không được chứa tên email của bạn. | PasswordPolicy |
| MSG368 | conflict | WINDOW_NOT_OPEN | The requests window of  |  | NextTermFeeService |
| MSG369 | badRequest | WRONG_PASSWORD | The current password is incorrect. | Mật khẩu hiện tại không đúng. | PasswordService |
