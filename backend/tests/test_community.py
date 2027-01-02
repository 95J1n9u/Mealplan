"""이야기(게시판·동네 맛집): 별명, 글, 댓글, 좋아요, 신고로 숨기기, 차단, 운영자."""

import httpx
import pytest
from sqlalchemy import delete, func, select

from app.auth.tokens import issue_access_token
from app.community_text import nickname_problem, problem
from app.config import get_settings
from app.db import get_session
from app.main import create_app
from app.models import Post, PostComment, User

B = "/v1/community"


class Person:
    """로그인한 사람 하나"""

    def __init__(self, client, user_id) -> None:
        self.c = client
        self.id = user_id
        self.h = {"Authorization": f"Bearer {issue_access_token(user_id)}"}

    async def call(self, method: str, path: str, body=None, ok=(200, 201, 204), **params):
        r = await self.c.request(method, B + path, json=body, params=params, headers=self.h)
        assert r.status_code in ok, r.text
        return r.json() if r.content else None

    async def join(self, name: str):
        await self.call("PUT", "/me", {"nickname": name, "agreed": True})
        return self

    async def post(self, **over):
        body = {"kind": "talk", "title": "첫 글", "body": "안녕하세요"} | over
        return await self.call("POST", "/posts", body)

    async def titles(self, **params) -> list[str]:
        return [p["title"] for p in (await self.call("GET", "/posts", **params))["posts"]]


@pytest.fixture
async def people(db_session, monkeypatch):
    """사람을 만드는 함수. 다른 글이 없는 상태에서 시작해요."""
    monkeypatch.setattr(get_settings(), "admin_kakao_ids", "c-admin")
    await db_session.execute(delete(Post))
    app = create_app()

    async def same_session():
        yield db_session

    app.dependency_overrides[get_session] = same_session
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as client:

        async def make(sub: str, nickname: str | None = None) -> Person:
            user = User(auth_provider="kakao", provider_sub=f"c-{sub}")
            db_session.add(user)
            await db_session.flush()
            p = Person(client, user.id)
            return await p.join(nickname) if nickname else p

        yield make


async def test_nickname_comes_first(people):
    a = await people("a")
    me = await a.call("GET", "/me")
    assert me["nickname"] is None and nickname_problem(me["suggestion"]) is None
    assert "서울" in me["sidos"] and not me["admin"]
    # 읽는 건 별명 없이도 돼요
    assert await a.titles() == []
    await a.call("POST", "/posts", {"kind": "talk", "title": "글", "body": "글"}, ok=(409,))
    # 규칙에 동의해야 해요
    await a.call("PUT", "/me", {"nickname": "감자", "agreed": False}, ok=(422,))
    await a.join("감자")
    b = await people("b")
    r = await b.call("PUT", "/me", {"nickname": "감자", "agreed": True}, ok=(409,))
    assert r["error"]["code"] == "nickname_taken"
    await b.call("PUT", "/me", {"nickname": "운영자님", "agreed": True}, ok=(422,))
    # 정한 뒤에는 바꿀 수 있어요
    await a.call("PUT", "/me", {"nickname": "고구마"})
    await b.join("감자")


async def test_post_like_comment_and_edit(people):
    a, b = await people("a", "감자"), await people("b", "두부")
    p = await a.post(title="  두부   팁 ", kind="tip", body="키친타월로\n\n\n\n물기를 빼요  ")
    assert p["title"] == "두부 팁" and p["body"] == "키친타월로\n\n물기를 빼요"
    assert p["mine"] and p["author"] == "감자" and "user_id" not in p

    seen = await b.call("PUT", f"/posts/{p['id']}/like")
    await b.call("PUT", f"/posts/{p['id']}/like")  # 두 번 눌러도 한 번
    assert seen["likes"] == 1 and seen["liked"] and not seen["mine"]
    assert (await b.call("DELETE", f"/posts/{p['id']}/like"))["likes"] == 0

    d = await b.call("POST", f"/posts/{p['id']}/comments", {"body": "고마워요"})
    d = await a.call("POST", f"/posts/{p['id']}/comments", {"body": "천만에요"})
    assert d["comments"] == 2
    assert [(c["author"], c["by_author"], c["mine"]) for c in d["comment_list"]] == [
        ("두부", False, False),
        ("감자", True, True),
    ]
    # 남의 글과 댓글은 못 고치고 못 지워요
    edit = {"kind": "tip", "title": "고침", "body": "고침"}
    await b.call("PUT", f"/posts/{p['id']}", edit, ok=(404,))
    await b.call("DELETE", f"/posts/{p['id']}", ok=(404,))
    await b.call("DELETE", f"/comments/{d['comment_list'][1]['id']}", ok=(404,))
    assert (await a.call("PUT", f"/posts/{p['id']}", edit))["edited"]
    await a.call("DELETE", f"/posts/{p['id']}")
    await b.call("GET", f"/posts/{p['id']}", ok=(404,))


async def test_places_are_found_by_region_and_words(people):
    a = await people("a", "감자")
    place = {"kind": "place", "title": "든든식당", "body": "반찬이 많아요"}
    await a.call("POST", "/posts", place, ok=(422,))  # 지역이 없어요
    await a.post(**place, sido="서울", area="망원동", menu="제육 정식")
    await a.post(**place | {"title": "바다횟집"}, sido="부산")
    await a.post(title="100% 통밀빵", sido="서울")
    assert await a.titles(kind="place") == ["바다횟집", "든든식당"]
    assert await a.titles(kind="place", sido="서울") == ["든든식당"]
    assert await a.titles(q="망원") == ["든든식당"]
    assert await a.titles(q="제육") == ["든든식당"]
    assert await a.titles(q="0%") == ["100% 통밀빵"]  # %도 글자 그대로 찾아요
    assert await a.titles(kind="talk", sido="서울") == []  # 맛집이 아니면 지역을 안 적어요


async def test_pages(people):
    a = await people("a", "감자")
    for i in range(5):
        await a.post(title=f"글{i}")
    first = await a.call("GET", "/posts", limit=3)
    assert [p["title"] for p in first["posts"]] == ["글4", "글3", "글2"]
    rest = await a.call("GET", "/posts", limit=3, before=first["next_before"])
    assert [p["title"] for p in rest["posts"]] == ["글1", "글0"] and rest["next_before"] is None
    for i in range(5):
        await a.post(title=f"더{i}")
    r = await a.call("POST", "/posts", {"kind": "talk", "title": "또", "body": "또"}, ok=(429,))
    assert r["error"]["code"] == "limit_reached"


async def test_reports_hide_a_post_and_admin_decides(people):
    a = await people("a", "감자")
    readers = [await people(f"r{i}") for i in range(4)]
    admin = await people("admin", "지기")
    p = await a.post(title="이상한 글")
    c = (await admin.call("POST", f"/posts/{p['id']}/comments", {"body": "댓글"}))["comment_list"][
        0
    ]
    await a.call("POST", "/reports", {"post_id": p["id"], "reason": "spam"}, ok=(422,))
    await readers[0].call("POST", "/reports", {"reason": "spam"}, ok=(422,))

    # 신고한 사람에게는 바로 안 보이고, 같은 사람이 또 신고해도 한 번만 세요
    for _ in range(3):
        await readers[0].call("POST", "/reports", {"post_id": p["id"], "reason": "spam"})
    assert await readers[0].titles() == []
    assert await readers[1].titles() == ["이상한 글"]
    await readers[1].call("POST", "/reports", {"post_id": p["id"], "reason": "spam"})
    await readers[2].call("POST", "/reports", {"post_id": p["id"], "reason": "abuse"})
    assert await readers[3].titles() == []
    await readers[3].call("GET", f"/posts/{p['id']}", ok=(404,))
    mine = (await a.call("GET", "/posts", mine=True))["posts"]
    assert mine[0]["hidden"]  # 글쓴이는 가려진 걸 알 수 있어요

    await a.call("GET", "/admin/reports", ok=(403,))
    await a.call("POST", "/admin/actions", {"post_id": p["id"], "action": "keep"}, ok=(403,))
    (row,) = await admin.call("GET", "/admin/reports")
    assert row["reasons"] == {"spam": 2, "abuse": 1} and row["hidden"] and row["author"] == "감자"
    await admin.call("POST", "/admin/actions", {"post_id": p["id"], "action": "keep"})
    assert await admin.call("GET", "/admin/reports") == []
    assert await readers[3].titles() == ["이상한 글"]
    # 괜찮다고 한 글은 신고가 더 와도 그대로예요
    await readers[3].call("POST", "/reports", {"post_id": p["id"], "reason": "spam"})
    assert await (await people("r9")).titles() == ["이상한 글"]

    # 댓글도 신고하고 숨겨요
    await readers[0].call("POST", "/reports", {"comment_id": c["id"], "reason": "abuse"})
    (row,) = await admin.call("GET", "/admin/reports")
    assert row["comment_id"] == c["id"] and row["post_id"] == p["id"] and not row["hidden"]

    await admin.call("POST", "/admin/actions", {"post_id": p["id"], "action": "suspend"})
    r = await a.call("POST", "/posts", {"kind": "talk", "title": "또", "body": "또"}, ok=(403,))
    assert r["error"]["code"] == "suspended"


async def test_block_hides_everything_from_that_person(people):
    a, b, c = await people("a", "감자"), await people("b", "두부"), await people("c", "현미")
    p = await a.post(title="감자 글")
    q = await b.post(title="두부 글")
    await b.call("POST", f"/posts/{p['id']}/comments", {"body": "두부 댓글"})
    await a.call("POST", "/blocks", {"post_id": q["id"]})
    await a.call("POST", "/blocks", {"post_id": p["id"]}, ok=(422,))
    assert await a.titles() == ["감자 글"]
    d = await a.call("GET", f"/posts/{p['id']}")
    assert d["comment_list"] == [] and d["comments"] == 0
    assert await c.titles() == ["두부 글", "감자 글"]
    assert await a.call("GET", "/blocks") == [{"nickname": "두부"}]
    await a.call("DELETE", "/blocks/두부")
    assert await a.titles() == ["두부 글", "감자 글"]


async def test_leaving_removes_posts(people, db_session):
    a, b = await people("a", "감자"), await people("b", "두부")
    p = await a.post()
    await b.call("POST", f"/posts/{p['id']}/comments", {"body": "댓글"})
    r = await a.c.delete("/v1/me", headers=a.h)
    assert r.status_code == 204
    assert await db_session.scalar(select(func.count()).select_from(Post)) == 0
    assert await db_session.scalar(select(func.count()).select_from(PostComment)) == 0


async def test_can_be_closed(people, monkeypatch):
    a = await people("a")
    monkeypatch.setattr(get_settings(), "community_enabled", False)
    r = await a.call("GET", "/posts", ok=(503,))
    assert r["error"]["code"] == "community_closed"


@pytest.mark.parametrize(
    "text",
    ["시1발", "ㅅㅂ 맛없네", "010-1234-5678로 연락", "https://a.com 보세요", "abc@def.com",
     "오픈채팅 오세요", "먹토 방법", "바카라", "shop.co.kr 에서 샀어요"],
)  # fmt: skip
def test_bad_words_are_stopped(text):
    assert problem(text)


@pytest.mark.parametrize(
    "text",
    ["다시 발라 주세요", "다시발라 구워요", "이건 보지 마세요", "새끼손가락만큼 넣어요",
     "시발점", "오징어 2마리 1.5kg 12,000원", "2026-12-25에 먹었어요", "소금 0.5g",
     "500-1000원", "자지 않고"],
)  # fmt: skip
def test_ordinary_words_pass(text):
    assert problem(text) is None
