"""먹은 메뉴 이름 찾기: 치는 중인 한글, 띄어쓰기, 두 글자 조각."""

from app.name_search import name_grams, norm_name, typing_forms


def test_typing_forms():
    assert typing_forms("감자조림") == ["감자조림", "감자조리"]
    assert typing_forms("감잦") == ["감잦", "감자"]  # 감자 + ㅈ
    assert typing_forms("감자조ㄹ") == ["감자조"]
    assert typing_forms("감자졸") == ["감자졸", "감자조"]
    assert typing_forms("  감자   조 ") == ["감자 조"]
    assert typing_forms("ㄱ") == []
    assert typing_forms("김") == ["김"]  # 한 글자는 받침을 떼지 않아요
    assert typing_forms("bar") == ["bar"]


def test_grams_ignore_spaces_and_case():
    assert norm_name("소고기 감자조림") == "소고기감자조림"
    assert name_grams("감자 조림") == name_grams("감자조림") == ["감자", "자조", "조림"]
    assert name_grams("BBQ") == ["bb", "bq"]
    assert name_grams("김") == ["김$"]
