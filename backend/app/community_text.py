"""이야기에 올리는 글 검사: 욕설·광고·연락처·몸을 해치는 정보를 올리기 전에 막아요.

완벽하게 거르려는 게 아니라 흔한 것만 막아요. 나머지는 신고와 운영자 숨기기로 다뤄요.
평범한 말("다시 발라", "보지 마세요", "새끼손가락")이 걸리지 않게 좁게 잡아요.
"""

import re

# 글자 사이에 기호나 숫자를 끼워 넣은 것도 잡아요 (시1발). 띄어쓰기는 넘지 않아요.
_GAP = r"[^가-힣ㄱ-ㅎa-zA-Z\s]*"


def _word(w: str) -> str:
    return _GAP.join(map(re.escape, w))


_ABUSE = re.compile(
    "|".join(
        [
            r"(?<!다)시" + _GAP + r"발(?![점역택])",
            *map(
                _word,
                (
                    "씨발", "씨팔", "ㅅㅂ", "ㅆㅂ", "병신", "ㅂㅅ", "지랄", "좆", "개새끼",
                    "개새기", "니애미", "느금마", "엠창", "창녀", "걸레년", "미친년", "미친놈",
                    "썅년",
                    "씹새", "한남충", "김치녀", "맘충", "틀딱", "섹스", "조건만남", "원나잇",
                ),
            ),
        ]
    )
)  # fmt: skip
_AD = re.compile(
    r"카지노|바카라|토토사이트|사설토토|대출상담|부업문의|수익인증|오픈채팅|오픈카톡|리딩방"
)
_LINK = re.compile(
    r"https?://|www\.|open\.kakao|t\.me/|[a-z0-9-]+\.(?:com|net|org|kr|co|io|me|shop|link|site)\b",
    re.IGNORECASE,
)
_CONTACT = re.compile(
    r"(?<!\d)01[016789][-.\s]?\d{3,4}[-.\s]?\d{4}(?!\d)|(?<!\d)0\d{1,2}-\d{3,4}-\d{4}(?!\d)"
    r"|[\w.+-]+@[\w-]+\.[\w.]+"
)
# 먹는 것을 다루는 앱이라 더 조심해요
_HARMFUL = re.compile(
    r"프로아나|먹토|씹뱉|씹고\s?뱉|뼈말라|개말라|무쫄|단식원\s?추천|변비약\s?다이어트"
)

# 운영자로 오해할 수 있는 별명
_RESERVED = ("운영자", "관리자", "든든이", "잇츠플랜", "영양사", "admin", "관리인", "고객센터")
_NICKNAME = re.compile(r"[가-힣a-zA-Z0-9]{2,10}")


def problem(*texts: str | None) -> str | None:
    """올릴 수 없는 글이면 까닭을 돌려줘요. 괜찮으면 None."""
    text = "\n".join(t for t in texts if t)
    if _HARMFUL.search(text):
        return (
            "몸을 해칠 수 있는 내용은 올릴 수 없어요. "
            "먹는 일로 많이 힘들면 정신건강 위기상담 1577-0199에서 이야기를 들어줘요"
        )
    if _ABUSE.search(text):
        return "다른 사람이 불편할 수 있는 말이 있어요. 고쳐서 올려 주세요"
    if _CONTACT.search(text):
        return "전화번호나 이메일은 올릴 수 없어요"
    if _LINK.search(text) or _AD.search(text):
        return "링크나 광고는 올릴 수 없어요"
    return None


def nickname_problem(name: str) -> str | None:
    if not _NICKNAME.fullmatch(name):
        return "별명은 한글, 영어, 숫자로 2~10글자예요"
    low = name.lower()
    if any(w in low for w in _RESERVED):
        return "운영자로 보일 수 있는 별명은 쓸 수 없어요"
    if problem(name):
        return "쓸 수 없는 말이 있어요. 다른 별명으로 해 주세요"
    return None


def tidy(text: str) -> str:
    """앞뒤 빈칸과 너무 많은 빈 줄을 정리해요."""
    lines = [ln.rstrip() for ln in text.replace("\r\n", "\n").strip().split("\n")]
    return re.sub(r"\n{3,}", "\n\n", "\n".join(lines))
