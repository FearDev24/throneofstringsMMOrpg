extends TestCase
## Readability (D-078): the text-size setting, the PC floor, text in fixed HUD boxes, the theme
## and the item details split into lines.

var _boost := 0
var _size := 0

func before_each() -> void:
	_boost = UiKit.text_boost
	_size = UiKit.text_size

func after_each() -> void:
	UiKit.text_boost = _boost
	UiKit.text_size = _size

func test_pc_text_has_a_12_px_floor_and_grows_with_the_setting() -> void:
	UiKit.text_boost = 4
	UiKit.text_size = 0
	assert_eq(UiKit.tsz(6), 12, "the smallest PC text is 12 px (was 10)")
	assert_eq(UiKit.tsz(7), 12, "detail text (tooltips, descriptions)")
	assert_eq(UiKit.tsz(9), 13, "body text")
	UiKit.text_size = 1
	assert_eq(UiKit.tsz(7), 14, "Large: +2 px")
	UiKit.text_size = 2
	assert_eq(UiKit.tsz(7), 16, "Larger: +4 px")
	assert_eq(UiKit.tsz(9), 17)
	assert_gt(UiKit.layout_k(), 1.3, "windows grow with the text on PC")

func test_fixed_hud_boxes_keep_their_size_and_grow_one_px_a_step() -> void:
	UiKit.text_boost = 4
	for step in 3:
		UiKit.text_size = step
		assert_eq(UiKit.tsz_hud(7), 10 + step, "bar values / hotkey labels at step %d" % step)
		assert_le_px(UiKit.tsz_hud(7), UiKit.tsz(7))

func assert_le_px(a: int, b: int) -> void:
	assert_true(a <= b, "HUD box text (%d) never larger than window text (%d)" % [a, b])

func test_mobile_grows_by_design_pixels_and_touch_labels_stay() -> void:
	UiKit.text_boost = 0
	for step in 3:
		UiKit.text_size = step
		assert_eq(UiKit.tsz(7), 7 + step, "mobile text +1 design px a step (x2-3 on screen)")
		assert_eq(UiKit.tsz_hud(7), 7, "touch-button labels keep fitting their buttons")
	assert_eq(UiKit.layout_k(), 1.0, "mobile windows keep their size")

func test_the_theme_follows_the_setting() -> void:
	UiKit.text_boost = 4
	UiKit.text_size = 0
	var t0 := UiKit.theme()
	UiKit.text_size = 2
	var t2 := UiKit.theme()
	assert_true(t0 != t2, "a new theme for a new text size")
	assert_eq(t2.default_font_size, UiKit.tsz(9))
	assert_gt(t2.get_constant("line_spacing", "Label"), t0.get_constant("line_spacing", "Label"), "more air between lines with bigger text")

func test_item_details_put_one_fact_per_line() -> void:
	var gd := GameData.get_instance()
	var lines := Windows.InventoryWindow.describe_lines(gd.item("dunestrider_scimitar"), {"id": "dunestrider_scimitar", "count": 1})
	assert_eq(str(lines[0][0]), gd.item("dunestrider_scimitar").name, "the name first, on its own")
	var all := ""
	for ln in lines:
		all += str(ln[0]) + "\n"
	assert_true(all.contains(Lang.t("Attack %d" % gd.item("dunestrider_scimitar").weapon.attack)), "what it does")
	assert_true(all.contains(Lang.t("Level %d" % gd.item("dunestrider_scimitar").level_req)), "what it needs")
	assert_true(lines.size() >= 3, "name, effect and requirement on separate lines")
	var potion := Windows.InventoryWindow.describe_lines(gd.item("health_potion"), {"id": "health_potion", "count": 5})
	assert_true(str(potion[0][0]).begins_with("5 "), "a stack shows its count in the title")
