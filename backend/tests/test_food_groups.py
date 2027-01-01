"""싫어하는 재료 묶기 (app/food_groups.py)."""

from app.food_groups import BROAD_BASE, choice_name, expand_ids, search_choices

NAMES = {
    1: "오이_개량종_생것",
    2: "오이_취청_생것",
    3: "호박_애호박_생것",
    4: "호박_단호박_생것",
    5: "돼지고기_삼겹살_생것",
    6: "돼지고기_앞다리_생것",
    7: "새우류_흰다리새우_생것",
    8: "새우류_젓갈_새우젓",
    9: "표고버섯_생것",
    10: "팽이버섯_생것",
    11: "고등어_생것",
    12: "쌀_백미",
}
USED = dict.fromkeys(NAMES, 3)


def test_any_variety_is_excluded_together():
    assert expand_ids([1], NAMES) == {1, 2}
    assert expand_ids([3], NAMES) == {3}  # 애호박만 싫어요
    assert expand_ids([-3], NAMES) == {3, 4}  # 호박 전체
    assert expand_ids([5], NAMES) == {5}  # 삼겹살만
    assert expand_ids([-5], NAMES) == {5, 6}  # 돼지고기 전체
    assert 8 not in expand_ids([7], NAMES)  # 새우젓은 따로
    assert expand_ids([999], NAMES) == set()


def test_broad_groups():
    mushroom = next(c for c in search_choices("버섯", NAMES, USED) if c.id <= BROAD_BASE)
    assert choice_name(mushroom.id, NAMES) == "버섯 전체"
    assert expand_ids([mushroom.id], NAMES) == {9, 10}
    fish = next(c for c in search_choices("생선", NAMES, USED) if c.id <= BROAD_BASE)
    assert expand_ids([fish.id], NAMES) == {11}


def test_search_shows_one_line_per_food():
    assert [c.name for c in search_choices("오이", NAMES, USED)] == ["오이"]
    names = [c.name for c in search_choices("돼지고기", NAMES, USED)]
    assert names[0] == "돼지고기 전체" and len(names) == 3
    for c in search_choices("호박", NAMES, USED):
        assert choice_name(c.id, NAMES) == c.name
    # 메뉴에 안 쓰는 재료는 쓰는 것이 있으면 안 보여요
    assert [c.name for c in search_choices("오이", NAMES, {1: 0, 2: 5})] == ["오이"]
