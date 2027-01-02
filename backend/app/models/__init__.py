"""SQLAlchemy 모델. Alembic autogenerate가 Base.metadata를 보도록 모델은 모두 여기서 import해요."""

from app.models.base import Base
from app.models.community import (
    CommunityMember,
    Post,
    PostComment,
    PostLike,
    PostReport,
    UserBlock,
)
from app.models.food import (
    Aisle,
    Dish,
    DishIngredient,
    Food,
    FoodAllergen,
    FoodUnit,
    LogFood,
    PurchaseUnit,
    RecipeStep,
)
from app.models.plan import ExtraFood, LlmCall, Plan, PlanMeal, PlanMealItem, ShoppingItem
from app.models.user import (
    AdReward,
    Consent,
    DishPref,
    Feedback,
    Profile,
    RefreshToken,
    Subscription,
    UsageCounter,
    User,
)
from app.models.video import DishVideo, VideoReport

__all__ = [
    "AdReward",
    "Aisle",
    "Base",
    "CommunityMember",
    "Consent",
    "Dish",
    "DishIngredient",
    "DishPref",
    "DishVideo",
    "ExtraFood",
    "Feedback",
    "Food",
    "FoodAllergen",
    "FoodUnit",
    "LlmCall",
    "LogFood",
    "Plan",
    "PlanMeal",
    "PlanMealItem",
    "Post",
    "PostComment",
    "PostLike",
    "PostReport",
    "Profile",
    "PurchaseUnit",
    "RecipeStep",
    "RefreshToken",
    "ShoppingItem",
    "Subscription",
    "UsageCounter",
    "User",
    "UserBlock",
    "VideoReport",
]
