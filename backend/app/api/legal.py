"""이용약관·개인정보처리방침 페이지. 스토어 등록과 앱의 '보기'에서 이 주소를 열어요."""

from functools import lru_cache
from html import escape
from importlib import resources
from typing import Literal

from fastapi import APIRouter
from fastapi.responses import HTMLResponse

from app.config import get_settings

router = APIRouter(tags=["legal"])

_PAGE = """<!doctype html>
<html lang="ko"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<style>
body{{font-family:-apple-system,BlinkMacSystemFont,"Apple SD Gothic Neo","Noto Sans KR",sans-serif;
max-width:720px;margin:0 auto;padding:24px 20px 48px;color:#333d4b;line-height:1.7;font-size:15px}}
h1{{font-size:24px;color:#191f28}} h2{{font-size:18px;color:#191f28;margin-top:32px}}
.meta{{color:#8b95a1}} table{{border-collapse:collapse;width:100%;font-size:13px}}
th,td{{border:1px solid #e5e8eb;padding:8px;text-align:left;vertical-align:top}}
th{{background:#f9fafb}}
</style></head><body>{body}</body></html>"""

_TITLES = {"terms": "잇츠플랜 이용약관", "privacy": "잇츠플랜 개인정보처리방침"}


@lru_cache
def _raw(doc: str) -> str:
    return resources.files("app.legal").joinpath(f"{doc}.html").read_text(encoding="utf-8")


def render(doc: Literal["terms", "privacy"]) -> str:
    s = get_settings()
    body = (
        _raw(doc)
        .replace("{operator}", escape(s.legal_operator))
        .replace("{contact}", escape(s.legal_contact))
        .replace("{effective_date}", escape(s.legal_effective_date))
    )
    return _PAGE.format(title=_TITLES[doc], body=body)


@router.get("/legal/{doc}", response_class=HTMLResponse, include_in_schema=False)
async def legal_page(doc: Literal["terms", "privacy"]) -> HTMLResponse:
    return HTMLResponse(render(doc))
