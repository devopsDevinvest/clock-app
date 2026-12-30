from extensions import db
import datetime

class Year(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    year = db.Column(db.Integer, nullable=False)
    company_id = db.Column(db.String(8), db.ForeignKey('company.id'), nullable=False)
    vacation_days_per_employee = db.Column(db.Integer, nullable=False, default=25)
    description = db.Column(db.Text)
    created_at = db.Column(db.DateTime, default=datetime.datetime.utcnow)
    holidays = db.relationship('Holiday', backref='year', lazy=True)
    
    __table_args__ = (db.UniqueConstraint('year', 'company_id', name='unique_year_per_company'),)

class HolidayType(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    code = db.Column(db.String(20), nullable=False)
    description = db.Column(db.Text, nullable=True)
    # Base multiplier (1.0 = normal pay, 2.0 = double pay)
    base_multiplier = db.Column(db.Float, nullable=False, default=1.0)
    # Add company_id to associate with a specific company
    company_id = db.Column(db.String(8), db.ForeignKey('company.id'), nullable=False)
    # Add year_id to associate with a specific year
    year_id = db.Column(db.Integer, db.ForeignKey('year.id'), nullable=False)
    holidays = db.relationship('Holiday', backref='holiday_type', lazy=True)
    # Add relationship to TimeRange model
    time_ranges = db.relationship('TimeRange', backref='holiday_type', lazy=True, 
                                cascade='all, delete-orphan')
    

class TimeRange(db.Model):
    id = db.Column(db.Integer, primary_key=True, autoincrement=True)  
    holiday_type_id = db.Column(db.Integer, db.ForeignKey('holiday_type.id'), nullable=False)
    start_time = db.Column(db.String(5), nullable=False)  # Format: "18:15"
    end_time = db.Column(db.String(5), nullable=False)    # Format: "20:00"
    multiplier = db.Column(db.Float, nullable=False)
    description = db.Column(db.String(100), nullable=True)
    
    __table_args__ = (
        db.UniqueConstraint('holiday_type_id', 'start_time', name='unique_start_time_per_holiday_type'),
    )


class Holiday(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    year_id = db.Column(db.Integer, db.ForeignKey('year.id'), nullable=False)
    date = db.Column(db.Date, nullable=False)
    holiday_type_id = db.Column(db.Integer, db.ForeignKey('holiday_type.id'), nullable=False)
    name = db.Column(db.String(100))
    
    __table_args__ = (db.UniqueConstraint('date', 'year_id', name='unique_date_per_year'),)