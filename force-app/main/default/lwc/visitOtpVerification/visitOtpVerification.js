import { LightningElement, api, track } from 'lwc';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import getDefaultPhone from '@salesforce/apex/VisitOtpController.getDefaultPhone';
import sendOtp from '@salesforce/apex/VisitOtpController.sendOtp';
import validateOtp from '@salesforce/apex/VisitOtpController.validateOtp';
import markFaultyVisit from '@salesforce/apex/VisitOtpController.markFaultyVisit';

export default class VisitOtpVerification extends LightningElement {
    _visitId;
    _defaultPhoneNumber;

    @api otpVerified = false;
    @api otpSent = false;

    @track displayPhone = '';
    @track otpCode = '';
    @track infoMessage = '';
    @track errorMessage = '';
    @track isBusy = false;

    userEditedPhone = false;
    apexLoadAttempted = false;

    @api
    get visitId() {
        return this._visitId;
    }
    set visitId(value) {
        this._visitId = value;
        this.tryLoadPhone();
    }

    @api
    get defaultPhoneNumber() {
        return this._defaultPhoneNumber;
    }
    set defaultPhoneNumber(value) {
        this._defaultPhoneNumber = value;
        if (value) {
            this.applyPhone(value);
        } else {
            this.tryLoadPhone();
        }
    }

    @api
    get phoneNumber() {
        return this.displayPhone;
    }
    set phoneNumber(value) {
        // Flow may re-bind stored output as empty; do not clear a loaded value.
        if (value && !this.userEditedPhone) {
            this.applyPhone(value);
        }
    }

    applyPhone(phone) {
        if (!phone || this.userEditedPhone) {
            return;
        }
        this.displayPhone = phone;
        this.emitChange('phoneNumber', phone);
    }

    tryLoadPhone() {
        if (this.displayPhone || this.userEditedPhone || this._defaultPhoneNumber) {
            return;
        }
        if (!this._visitId || this.apexLoadAttempted) {
            return;
        }
        this.apexLoadAttempted = true;
        this.loadPhoneFromApex();
    }

    async loadPhoneFromApex() {
        try {
            const phone = await getDefaultPhone({ visitId: this._visitId });
            if (phone) {
                this.applyPhone(phone);
            }
        } catch (error) {
            this.errorMessage = this.parseError(error);
        }
    }

    handlePhoneChange(event) {
        this.userEditedPhone = true;
        this.displayPhone = event.detail.value;
        this.emitChange('phoneNumber', this.displayPhone);
        this.otpVerified = false;
        this.emitChange('otpVerified', false);
    }

    handleOtpChange(event) {
        this.otpCode = event.detail.value;
        this.otpVerified = false;
        this.emitChange('otpVerified', false);
    }

    async handleSendOtp() {
        if (!this.displayPhone) {
            this.errorMessage = 'Doctor mobile number is required.';
            return;
        }

        this.isBusy = true;
        this.clearMessages();
        try {
            const response = await sendOtp({
                visitId: this._visitId,
                phoneNumber: this.displayPhone
            });
            if (response?.success) {
                this.otpSent = true;
                this.emitChange('otpSent', true);
                this.infoMessage = response.message || 'OTP sent successfully.';
                if (response?.stubOtp) {
                    this.infoMessage += ' Test OTP: ' + response.stubOtp;
                }
            } else {
                this.errorMessage = response?.message || 'Unable to send OTP.';
            }
        } catch (error) {
            this.errorMessage = this.parseError(error);
        } finally {
            this.isBusy = false;
        }
    }

    async validateOtpInline() {
        if (this.otpVerified) {
            return { valid: true };
        }

        if (!this.otpCode) {
            return { valid: false, message: 'Please enter OTP code.' };
        }

        const response = await validateOtp({
            visitId: this._visitId,
            otpCode: this.otpCode
        });

        if (response?.success && response?.otpVerified) {
            this.otpVerified = true;
            this.emitChange('otpVerified', true);
            return { valid: true };
        }

        return {
            valid: false,
            message: response?.message || 'Invalid OTP. Visit marked as faulty.'
        };
    }

    async handleMarkFaulty() {
        this.isBusy = true;
        this.clearMessages();
        try {
            await markFaultyVisit({
                visitId: this._visitId,
                phoneNumber: this.displayPhone
            });
            this.errorMessage = 'Visit marked as faulty because OTP was not provided successfully.';
            this.otpVerified = false;
            this.emitChange('otpVerified', false);
        } catch (error) {
            this.errorMessage = this.parseError(error);
        } finally {
            this.isBusy = false;
        }
    }

    @api
    async validate() {
        if (this.otpVerified) {
            return { isValid: true };
        }

        if (!this.otpSent) {
            return { isValid: false, errorMessage: 'Please send OTP first.' };
        }

        try {
            const result = await this.validateOtpInline();
            if (result.valid) {
                return { isValid: true };
            }
            return { isValid: false, errorMessage: result.message };
        } catch (error) {
            return { isValid: false, errorMessage: this.parseError(error) };
        }
    }

    clearMessages() {
        this.infoMessage = '';
        this.errorMessage = '';
    }

    emitChange(name, value) {
        this.dispatchEvent(new FlowAttributeChangeEvent(name, value));
    }

    parseError(error) {
        return error?.body?.message || error?.message || 'Unexpected error.';
    }
}
