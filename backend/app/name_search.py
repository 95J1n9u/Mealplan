"""음식 이름 찾기 도우미.

식약처 표(log_foods)는 41만 줄이라 `ILIKE '%감자%'`로 찾으면 글자를 칠 때마다 표를 처음부터 끝까지
읽어서 느렸어요. 이름을 두 글자씩 잘라(name_grams) 색인해 두고 그 조각으로 찾아요
(마이그레이션 0018).
띄어쓰기는 없는 셈 쳐요 (소고기감자조림 = 소고기 감자조림).
"""

HANGUL_FIRST, HANGUL_LAST = 0xAC00, 0xD7A3
# 한글 낱자 (ㄱ~ㅣ): 아직 다 안 친 글자
JAMO_FIRST, JAMO_LAST = 0x3131, 0x318E


def norm_name(name: str) -> str:
    """견줄 때 쓰는 이름: 소문자, 띄어쓰기 없음 (DB의 name_grams와 같은 규칙)."""
    return name.lower().replace(" ", "")


def name_grams(term: str) -> list[str]:
    """찾을 말의 두 글자 조각. 한 글자(김, 빵)는 그 글자로 끝나는 이름만 찾아요."""
    t = norm_name(term)
    if len(t) == 1:
        return [t + "$"]
    return sorted({t[i : i + 2] for i in range(len(t) - 1)})


def typing_forms(q: str) -> list[str]:
    """치는 중인 한글도 찾게: 그대로 → 마지막 받침을 뗀 말.

    "감자조림"을 치는 동안 "감잦"(감자 + ㅈ), "감자조ㄹ", "감자졸"이 차례로 와요. 그대로 찾으면
    없다고 나와서, 메뉴가 없는 것처럼 보였어요 (2026-12-25). 결과가 없을 때만 뒤엣것으로 찾아요.
    """
    q = " ".join(q.split())
    while q and JAMO_FIRST <= ord(q[-1]) <= JAMO_LAST:
        q = q[:-1].rstrip()
    if not q:
        return []
    out = [q]
    code = ord(q[-1])
    if len(q) >= 2 and HANGUL_FIRST <= code <= HANGUL_LAST and (jong := (code - HANGUL_FIRST) % 28):
        out.append(q[:-1] + chr(code - jong))
    return out
