from collections.abc import AsyncGenerator
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase

from app.config import settings


class Base(DeclarativeBase):
    pass


engine = create_async_engine(
    settings.DATABASE_URL,
    echo=False,
    future=True,
)

AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autoflush=False,
)


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    async with AsyncSessionLocal() as session:
        yield session


async def init_db() -> None:
    # Import models so metadata is populated before creating tables.
    from sqlalchemy import select, text
    from app import models  # noqa: F401
    from app.security import hash_password

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
        try:
            await conn.execute(
                text("ALTER TABLE users ADD COLUMN sms_alerts_enabled BOOLEAN NOT NULL DEFAULT 1")
            )
        except Exception:
            pass

    # Seed pre-registered FLAMORA demo/test account if missing
    async with AsyncSessionLocal() as session:
        existing = (
            await session.execute(
                select(models.User).where(models.User.email == "flamora754@gmail.com")
            )
        ).scalar_one_or_none()
        if not existing:
            session.add(
                models.User(
                    email="flamora754@gmail.com",
                    full_name="FLAMORA Owner",
                    password_hash=hash_password("Flamora1234"),
                    preferred_language="ar",
                    role="owner",
                )
            )
            await session.commit()
