from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import User
from app.schemas import (
    AuthResponse,
    FirebaseLoginRequest,
    ForgotPasswordRequest,
    LoginRequest,
    RegisterRequest,
    UserOut,
    UserUpdateRequest,
)
from app.security import (
    create_access_token,
    get_current_user,
    hash_password,
    verify_firebase_id_token,
    verify_password,
)

router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
async def register(req: RegisterRequest, db: Annotated[AsyncSession, Depends(get_db)]):
    existing = await db.execute(select(User).where(User.email == req.email.lower()))
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Email already registered")

    user = User(
        email=req.email.lower(),
        full_name=req.full_name,
        phone=req.phone,
        password_hash=hash_password(req.password),
        preferred_language=req.preferred_language,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)

    token = create_access_token(user.id, user.email, user.role)
    return AuthResponse(access_token=token, user=UserOut.model_validate(user))


@router.post("/login", response_model=AuthResponse)
async def login(req: LoginRequest, db: Annotated[AsyncSession, Depends(get_db)]):
    res = await db.execute(select(User).where(User.email == req.email.lower()))
    user = res.scalar_one_or_none()
    if not user or not verify_password(req.password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid email or password")
    if not user.is_active:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Account disabled")

    token = create_access_token(user.id, user.email, user.role)
    return AuthResponse(access_token=token, user=UserOut.model_validate(user))


@router.post("/firebase-login", response_model=AuthResponse)
async def firebase_login(req: FirebaseLoginRequest, db: Annotated[AsyncSession, Depends(get_db)]):
    claims = verify_firebase_id_token(req.id_token)
    if not claims:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase authentication is disabled or token is invalid",
        )
    uid = claims.get("uid")
    email = (claims.get("email") or "").lower()
    if not uid or not email:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Firebase token missing uid/email")

    res = await db.execute(select(User).where((User.firebase_uid == uid) | (User.email == email)))
    user = res.scalar_one_or_none()
    if not user:
        user = User(
            firebase_uid=uid,
            email=email,
            full_name=req.full_name or claims.get("name") or email.split("@")[0],
            password_hash=hash_password(uid),
            preferred_language=req.preferred_language,
        )
        db.add(user)
        await db.commit()
        await db.refresh(user)

    token = create_access_token(user.id, user.email, user.role)
    return AuthResponse(access_token=token, user=UserOut.model_validate(user))


@router.post("/forgot-password")
async def forgot_password(req: ForgotPasswordRequest, db: Annotated[AsyncSession, Depends(get_db)]):
    # Never disclose whether an email exists; integrate Firebase/SMTP reset link in production.
    res = await db.execute(select(User).where(User.email == req.email.lower()))
    _ = res.scalar_one_or_none()
    return {
        "status": "accepted",
        "message": "If an account exists for this email, password recovery instructions have been queued.",
    }


@router.get("/me", response_model=UserOut)
async def get_profile(user: Annotated[User, Depends(get_current_user)]):
    return UserOut.model_validate(user)


@router.patch("/me", response_model=UserOut)
async def update_profile(
    req: UserUpdateRequest,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    for field, value in req.model_dump(exclude_unset=True).items():
        setattr(user, field, value)
    await db.commit()
    await db.refresh(user)
    return UserOut.model_validate(user)
