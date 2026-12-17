"""입맛: 특징, 가중치, 1·2단계 고르기, 요약."""

import random

from app.planner.taste import (
    MAX_WEIGHT,
    MIN_WEIGHT,
    Taste,
    build_taste,
    features,
    first_round,
    nudge,
    onboarding_scores,
    second_round,
    summary,
)
from app.planner.types import Dish, Macros


def _d(i, name, role, foods=(), cuisine="korean", tags=(), liquid=False, unusual=False):
    return Dish(
        id=i,
        name=name,
        slot_role=role,
        per_serving=Macros(300, 20, 30, 10),
        main_foods=tuple(foods),
        cuisine=cuisine,
        tags=frozenset(tags),
        liquid=liquid,
        unusual=unusual,
    )


CATALOG = [
    _d(1, "닭가슴살 구이", "main", ["닭고기"]),
    _d(2, "닭갈비 볶음", "main", ["닭고기", "양배추"], tags=["매운맛"]),
    _d(3, "제육볶음", "main", ["돼지고기"], tags=["매운맛"]),
    _d(4, "고등어 조림", "main", ["고등어", "무"]),
    _d(5, "두부 조림", "main", ["두부"]),
    _d(6, "소불고기", "main", ["소고기"]),
    _d(10, "닭가슴살 덮밥", "one_dish", ["쌀밥", "닭고기"], tags=["덮밥"]),
    _d(11, "김치볶음밥", "one_dish", ["쌀밥", "배추김치"], tags=["볶음밥"]),
    _d(12, "토마토 파스타", "one_dish", ["스파게티", "토마토"], cuisine="western", tags=["면"]),
    _d(13, "잔치국수", "one_dish", ["소면", "애호박"], tags=["국수"], liquid=True),
    _d(20, "된장찌개", "soup", ["된장", "두부"], liquid=True),
    _d(21, "미역국", "soup", ["미역", "소고기"], liquid=True),
    _d(22, "김치찌개", "soup", ["배추김치", "돼지고기"], liquid=True, tags=["매운맛"]),
    _d(23, "달걀국", "soup", ["달걀", "파"], liquid=True),
    _d(30, "시금치나물", "side", ["시금치"]),
    _d(31, "멸치볶음", "side", ["멸치"]),
    _d(32, "계란말이", "side", ["달걀", "파"]),
    _d(33, "오이무침", "side", ["오이"]),
    _d(40, "흰쌀밥", "staple", ["쌀밥"], tags=["기본밥"]),
    _d(41, "괴상한 창작 요리", "main", ["닭고기"], unusual=True),
]
BY_ID = {d.id: d for d in CATALOG}


def test_features():
    assert features(BY_ID[2]) == {"fam:chicken", "cook:볶음", "spicy"}
    assert "cook:국물" in features(BY_ID[20])
    assert "cook:무침" in features(BY_ID[30])
    assert "style:면 요리" in features(BY_ID[12]) and "cui:western" in features(BY_ID[12])


def test_empty_taste_is_neutral():
    t = build_taste({}, CATALOG)
    assert all(t.weight(d) == 1.0 for d in CATALOG)
    assert Taste().weight(BY_ID[1]) == 1.0


def test_liked_dish_and_its_features_weigh_more():
    t = build_taste(onboarding_scores(liked=[1, 2], disliked=[4]), CATALOG)
    # 좋아한 메뉴 > 같은 특징(닭고기) 메뉴 > 상관없는 메뉴, 싫어한 메뉴는 1보다 작아요
    assert t.weight(BY_ID[1]) > t.weight(BY_ID[10]) > t.weight(BY_ID[30]) == 1.0
    assert t.weight(BY_ID[4]) < 1.0
    assert t.weight(BY_ID[4]) < 1.0
    assert all(MIN_WEIGHT <= t.weight(d) <= MAX_WEIGHT for d in CATALOG)
    # 한 번 본 특징은 0 쪽으로 줄여서 단정하지 않아요 (1개 → 1/3)
    assert 0 < t.feature_scores["fam:chicken"] < 1


def test_nudge_stays_in_range():
    assert nudge(0.9, 0.3) == 1.0
    assert nudge(-0.9, -0.3) == -1.0
    assert nudge(0.0, -0.3) == -0.3


def test_first_round_is_diverse_and_skips_rice_and_unusual():
    out = first_round(CATALOG, random.Random(1))
    roles = [d.slot_role for d in out]
    assert roles.count("main") == 4 and roles.count("soup") == 3
    assert roles.count("one_dish") == 3 and roles.count("side") == 2
    ids = {d.id for d in out}
    assert 40 not in ids and 41 not in ids
    mains = [d for d in out if d.slot_role == "main"]
    fams = [f for d in mains for f in features(d) if f.startswith("fam:")]
    assert len(set(fams)) == len(fams)  # 주반찬 4개의 단백질 재료가 모두 달라요


def test_second_round_mixes_similar_and_new():
    shown = [d.id for d in first_round(CATALOG, random.Random(1))]
    liked = [i for i in shown if "fam:chicken" in features(BY_ID[i])] or [1]
    out = second_round(CATALOG, liked, [], shown, random.Random(2), size=6)
    ids = [d.id for d in out]
    assert len(ids) == len(set(ids)) == 6
    assert not set(ids) & set(shown)
    assert any("fam:chicken" in features(d) for d in out)  # 닮은 메뉴가 있어요


def test_summary_labels():
    t = build_taste(onboarding_scores(liked=[1, 2, 10], disliked=[4, 12]), CATALOG)
    s = summary(t)
    assert s.likes[0] == "닭고기 요리"
    assert "생선 요리" in s.dislikes or "양식" in s.dislikes
