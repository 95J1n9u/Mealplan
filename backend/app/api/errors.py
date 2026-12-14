"""오류 응답은 항상 {"error": {"code": ..., "message": ...}} 모양이에요 (명세서 "API 명세")."""

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel
from starlette.exceptions import HTTPException as StarletteHTTPException


class ErrorBody(BaseModel):
    code: str
    message: str


class ErrorResponse(BaseModel):
    error: ErrorBody


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str) -> None:
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message


def unauthorized(message: str = "다시 로그인해 주세요") -> ApiError:
    return ApiError(401, "unauthorized", message)


def not_found(message: str = "찾을 수 없어요") -> ApiError:
    return ApiError(404, "not_found", message)


def premium_required(message: str = "유료 구독에서 쓸 수 있어요") -> ApiError:
    return ApiError(403, "premium_required", message)


def limit_reached(message: str) -> ApiError:
    return ApiError(429, "limit_reached", message)


def validation_error(message: str) -> ApiError:
    return ApiError(422, "validation_error", message)


# OpenAPI 문서에 오류 응답 모양을 보여 주려고 라우터에 붙여요.
ERROR_RESPONSES: dict[int | str, dict] = {
    401: {"model": ErrorResponse, "description": "unauthorized"},
    404: {"model": ErrorResponse, "description": "not_found"},
    422: {"model": ErrorResponse, "description": "validation_error"},
}


def _body(code: str, message: str) -> dict:
    return {"error": {"code": code, "message": message}}


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_: Request, exc: ApiError) -> JSONResponse:
        return JSONResponse(_body(exc.code, exc.message), status_code=exc.status)

    @app.exception_handler(RequestValidationError)
    async def _validation(_: Request, exc: RequestValidationError) -> JSONResponse:
        first = exc.errors()[0] if exc.errors() else {}
        where = ".".join(str(p) for p in first.get("loc", ()) if p != "body")
        message = f"입력값을 확인해 주세요: {where}" if where else "입력값을 확인해 주세요"
        return JSONResponse(_body("validation_error", message), status_code=422)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, exc: StarletteHTTPException) -> JSONResponse:
        codes = {401: "unauthorized", 403: "forbidden", 404: "not_found", 405: "not_allowed"}
        code = codes.get(exc.status_code, "error")
        message = "찾을 수 없어요" if exc.status_code == 404 else str(exc.detail)
        return JSONResponse(_body(code, message), status_code=exc.status_code, headers=exc.headers)
