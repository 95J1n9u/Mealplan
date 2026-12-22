"""요리 영상 설명란 시트 내려받기 (개발용, 한때만 써요).

PC 없이 레시피를 영상에 맞추려고, 서버가 켜질 때 scripts.video_descriptions가 만든
파일(공개된 유튜브 제목·설명란만, 키·사용자 정보 없음)을 그대로 내려줘요. 파일이 없으면 404.
다 쓰면 Start Command에서 그 단계를 빼서 파일이 다시 생기지 않게 해요.
"""

from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse

from scripts.video_descriptions import OUT

router = APIRouter(tags=["dev"])


@router.get("/video-descriptions.csv", include_in_schema=False)
async def video_descriptions() -> FileResponse:
    if not OUT.exists():
        raise HTTPException(status_code=404, detail="no file")
    return FileResponse(OUT, media_type="text/csv; charset=utf-8")
