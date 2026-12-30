from datetime import datetime, timedelta
from extensions import db
from models import LoginAttempt

def cleanup_login_attempts():
    """Delete login attempts older than one day. Run with "flask cleanup-login-attempts"."""
    cutoff = datetime.utcnow() - timedelta(days=1)
    deleted = LoginAttempt.query.filter(LoginAttempt.attempt_time < cutoff).delete()
    db.session.commit()
    return deleted
