from extensions import db
from flask_login import UserMixin

class User(UserMixin, db.Model):
    id = db.Column(db.Integer, primary_key=True)
    first_name = db.Column(db.String(150), nullable=False)
    last_name = db.Column(db.String(150), nullable=False)
    email = db.Column(db.String(150), unique=True, nullable=False)
    password = db.Column(db.String(150), nullable=False)
    company_id = db.Column(db.String(8), db.ForeignKey('company.id'), nullable=False)
    role = db.Column(db.String(50), nullable=False, default='worker')
    remaining_vacation_days = db.Column(db.Integer, nullable=False, default=25)

    __table_args__ = (db.UniqueConstraint('first_name', 'last_name', 'company_id', name='unique_name_per_company'),)