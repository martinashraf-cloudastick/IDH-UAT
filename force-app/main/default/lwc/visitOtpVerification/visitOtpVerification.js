import { LightningElement, api, track, wire } from 'lwc';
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
    @track phoneInputKey = 0;
    @track otpCode = '';
    @track infoMessage = '';
    @track errorMessage = '';
    @track isBusy = false;

    userEditedPhone = false;

    @api
    get visitId() {
        return this._visitId;
    }
    set visitId(value) {
        this._visitId = value;
        this.schedulePhoneInit();
    }

    @api
    get defaultPhoneNumber() {
        return this._defaultPhoneNumber;
    }
    set defaultPhoneNumber(value) {
        this._defaultPhoneNumber = value;
        this.schedulePhoneInit();
    }

    @api
    get phoneNumber() {
        return this.displayPhone;
    }
    set phoneNumber(value) {
        // Flow may re-bind stored output as empty; do not clear a loaded value.
        if (value && !this.userEditedPhone && !this.displayPhone) {
            this.applyPhone(value);
        }
    }

    @wire(getDefaultPhone, { visitId: '$visitId' })
    wiredDefaultPhone({ data, error }) {
        if (this.userEditedPhone || this.displayPhone || this.getFlowPhone()) {
            return;
        }
        if (data) {
            this.applyPhone(data);
        } else if (error) {
            this.errorMessage = this.parseError(error);
        }
    }

    renderedCallback() {
        this.schedulePhoneInit();
    }

    schedulePhoneInit() {
        Promise.resolve().then(() => this.initializePhone());
    }

    getFlowPhone() {
        const phone = (this._defaultPhoneNumber || '').trim();
        return phone || null;
    }

    initializePhone() {
        if (this.userEditedPhone || this.displayPhone) {
            return;
        }

        const flowPhone = this.getFlowPhone();
        if (flowPhone) {
            this.applyPhone(flowPhone);
        }
    }

    applyPhone(phone) {
        const normalized = (phone || '').trim();
        if (!normalized || this.userEditedPhone) {
            return;
        }
        if (this.displayPhone === normalized) {
            return;
        }
        this.displayPhone = normalized;
        this.phoneInputKey += 1;
        this.emitChange('phoneNumber', normalized);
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
