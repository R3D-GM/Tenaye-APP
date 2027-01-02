import logging
import smtplib
from email.message import EmailMessage

from app.core.config import get_settings

logger = logging.getLogger("tenaye.email")


def send_password_reset_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. Password reset code for %s: %s",
            recipient_email,
            code,
        )
        print(f"[DEV] Password reset code for {recipient_email}: {code}")
        return

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = "Tenaye password reset code"
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(
        "Your Tenaye password reset code is:\n\n"
        f"{code}\n\n"
        f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
        "If you did not request a password reset, you can ignore this email."
    )

    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
        server.starttls()
        server.login(settings.smtp_username, settings.smtp_password.get_secret_value())
        server.send_message(message)



def send_verification_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. Email verification code for %s: %s",
            recipient_email,
            code,
        )
        print(f"[DEV] Email verification code for {recipient_email}: {code}")
        return

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = "Tenaye email verification code"
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(
        "Welcome to Tenaye! Your email verification code is:\n\n"
        f"{code}\n\n"
        f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
        "If you did not create a Tenaye account, you can ignore this email."
    )
    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
        server.starttls()
        server.login(settings.smtp_username, settings.smtp_password.get_secret_value())
        server.send_message(message)
