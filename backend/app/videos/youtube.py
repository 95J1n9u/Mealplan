"""유튜브 Data API v3 연결.

키는 서버 환경변수 YOUTUBE_API_KEY에만 둬요 (CLAUDE.md 규칙 5). 키는 주소가 아니라
X-Goog-Api-Key 헤더로 보내서 접속 기록에 남지 않게 해요.

할당량: 하루 10,000단위. 검색(search.list) 1번 100단위, 영상 정보(videos.list) 50개까지 1단위.
테스트에서는 같은 모양(YouTube 프로토콜)의 가짜로 바꿔 끼워요.
"""

import re
from dataclasses import dataclass
from typing import Protocol

import httpx

API = "https://www.googleapis.com/youtube/v3"
SEARCH_COST = 100
DETAILS_COST = 1


@dataclass(frozen=True)
class VideoInfo:
    id: str
    title: str
    channel: str
    duration_s: int
    view_count: int
    embeddable: bool
    public: bool
    live: bool = False
    description: str = ""  # 설명란 (재료 목록이 있으면 레시피와 맞춰 봐요)


class YouTubeError(Exception):
    """유튜브 API 오류. 키가 틀렸거나 네트워크 문제예요."""


class QuotaExceeded(YouTubeError):
    """오늘 할당량을 다 썼어요. 내일(태평양 시간 자정) 다시 해요."""


class YouTube(Protocol):
    async def search(self, query: str, max_results: int = 10) -> list[str]:
        """검색해서 영상 id를 돌려줘요 (100단위)."""
        ...

    async def details(self, ids: list[str]) -> list[VideoInfo]:
        """영상 정보. 지워졌거나 못 찾는 영상은 빠져요 (50개까지 1단위)."""
        ...


_DURATION = re.compile(r"P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$")


def parse_duration(text: str) -> int:
    """ISO 8601 길이(PT4M13S)를 초로 바꿔요. 모르면 0."""
    m = _DURATION.match(text or "")
    if not m:
        return 0
    d, h, mi, s = (int(x) if x else 0 for x in m.groups())
    return ((d * 24 + h) * 60 + mi) * 60 + s


def video_info(item: dict) -> VideoInfo:
    snippet = item.get("snippet", {})
    status = item.get("status", {})
    stats = item.get("statistics", {})
    return VideoInfo(
        id=item["id"],
        title=snippet.get("title", ""),
        channel=snippet.get("channelTitle", ""),
        duration_s=parse_duration(item.get("contentDetails", {}).get("duration", "")),
        view_count=int(stats.get("viewCount", 0) or 0),
        embeddable=bool(status.get("embeddable", False)),
        public=status.get("privacyStatus") == "public",
        live=snippet.get("liveBroadcastContent", "none") != "none",
        description=snippet.get("description", ""),
    )


class YouTubeApi:
    def __init__(self, api_key: str, *, timeout: float = 10.0) -> None:
        self._headers = {"X-Goog-Api-Key": api_key}
        self._timeout = timeout

    async def _get(self, path: str, params: dict) -> dict:
        async with httpx.AsyncClient(timeout=self._timeout) as client:
            r = await client.get(f"{API}/{path}", params=params, headers=self._headers)
        if r.status_code == 200:
            return r.json()
        reasons = set()
        try:
            for e in r.json().get("error", {}).get("errors", []):
                reasons.add(e.get("reason", ""))
        except ValueError:
            pass
        if reasons & {"quotaExceeded", "dailyLimitExceeded", "rateLimitExceeded"}:
            raise QuotaExceeded("유튜브 할당량을 다 썼어요")
        # 키 값은 메시지에 넣지 않아요
        raise YouTubeError(f"유튜브 API 오류 {r.status_code} {sorted(reasons)}")

    async def search(self, query: str, max_results: int = 10) -> list[str]:
        body = await self._get(
            "search",
            {
                "part": "id",
                "q": query,
                "type": "video",
                "maxResults": max_results,
                "regionCode": "KR",
                "relevanceLanguage": "ko",
                "videoEmbeddable": "true",
                "safeSearch": "strict",
            },
        )
        return [i["id"]["videoId"] for i in body.get("items", []) if "videoId" in i.get("id", {})]

    async def details(self, ids: list[str]) -> list[VideoInfo]:
        out: list[VideoInfo] = []
        for start in range(0, len(ids), 50):
            chunk = ids[start : start + 50]
            body = await self._get(
                "videos",
                {
                    "part": "snippet,contentDetails,statistics,status",
                    "id": ",".join(chunk),
                    "maxResults": 50,
                },
            )
            out.extend(video_info(i) for i in body.get("items", []))
        return out

    async def descriptions(self, ids: list[str]) -> dict[str, tuple[str, str, str]]:
        """영상 id → (제목, 채널, 설명란). 50개에 1단위만 써요.

        레시피 재료를 영상에 맞출 때 써요.
        """
        out: dict[str, tuple[str, str, str]] = {}
        for start in range(0, len(ids), 50):
            chunk = ids[start : start + 50]
            body = await self._get(
                "videos", {"part": "snippet", "id": ",".join(chunk), "maxResults": 50}
            )
            for item in body.get("items", []):
                sn = item.get("snippet", {})
                out[item["id"]] = (
                    sn.get("title", ""),
                    sn.get("channelTitle", ""),
                    sn.get("description", ""),
                )
        return out
