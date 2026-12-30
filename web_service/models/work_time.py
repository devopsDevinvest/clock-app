from extensions import db

class WorkTime(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    clock_in = db.Column(db.String(50), nullable=False)
    clock_out = db.Column(db.String(50), nullable=False)
    user_id = db.Column(db.Integer, db.ForeignKey('user.id'), nullable=False)
    company_id = db.Column(db.String(8), db.ForeignKey('company.id'), nullable=False)
    # Using String instead of Enum for better MSSQL compatibility
    type_of_worktime = db.Column(db.String(20), nullable=False, default='regular')
    pay_type = db.Column(db.String(20), nullable=False, default='OB1')

    def to_dict(self):
        return {
            'id': str(self.id),
            'clockIn': self.clock_in,
            'clockOut': self.clock_out,
            'userId': str(self.user_id),
            'companyId': str(self.company_id),
            'typeOfWorktime': self.type_of_worktime,
            'payType': self.pay_type
        }