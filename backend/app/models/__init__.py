"""SQLAlchemy 모델. Alembic autogenerate가 Base.metadata를 보도록 모델은 여기서 import해요."""

from app.models.base import Base

__all__ = ["Base"]
