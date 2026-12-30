from extensions import db
import uuid
from datetime import datetime, timedelta

class Company(db.Model):
    id = db.Column(db.String(8), primary_key=True)
    name = db.Column(db.String(150), unique=True, nullable=False)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    expires_at = db.Column(db.DateTime, nullable=True)  # None means no expiration (paid account)
    is_trial = db.Column(db.Boolean, default=True)
    users = db.relationship('User', backref='company', lazy=True)
    work_times = db.relationship('WorkTime', backref='company', lazy=True)
    worker_limit = db.Column(db.Integer, nullable=False, default=5)
    logo_path = db.Column(db.String(255), nullable=True)
    
    @staticmethod
    def generate_id():
        """Generate an 8-character company ID"""
        return uuid.uuid4().hex[:8].upper()
    
    @property
    def is_expired(self):
        """Check if the company subscription has expired."""
        if self.expires_at is None:
            return False  # No expiration date means paid account
        return datetime.utcnow() > self.expires_at
    
    @property
    def days_until_expiry(self):
        """Get the number of days until expiry."""
        if self.expires_at is None:
            return None  # No expiration
        delta = self.expires_at - datetime.utcnow()
        return max(0, delta.days)
    
    def set_trial_period(self, days=30):
        """Set the company to trial mode with specified duration."""
        self.is_trial = True
        self.expires_at = datetime.utcnow() + timedelta(days=days)
    
    def convert_to_paid(self):
        """Convert company from trial to paid (removes expiration)."""
        self.is_trial = False
        self.expires_at = None