from fastapi import FastAPI

from app.api import health

app = FastAPI(title="식단표 API", version="0.1.0")

# /health는 배포 확인용이라 /v1 밖에 둬요. 기능 API는 /v1 아래에 붙여요.
app.include_router(health.router)
