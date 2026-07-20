import { LightningElement, api, wire, track } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class MrmDisplayMap extends LightningElement {
    @api recordId;
    @api zoomLevel = 14;

    @track mapMarkers = [];
    @track _fields = [];

    _objectApiName;
    _latitudeField;
    _longitudeField;

    @api
    get objectApiName() {
        return this._objectApiName;
    }
    set objectApiName(value) {
        this._objectApiName = value;
        this._rebuildFields();
    }

    @api
    get latitudeField() {
        return this._latitudeField;
    }
    set latitudeField(value) {
        this._latitudeField = value;
        this._rebuildFields();
    }

    @api
    get longitudeField() {
        return this._longitudeField;
    }
    set longitudeField(value) {
        this._longitudeField = value;
        this._rebuildFields();
    }

    get hasMarkers() {
        return this.mapMarkers.length > 0;
    }

    _rebuildFields() {
        if (this._objectApiName && this._latitudeField && this._longitudeField) {
            this._fields = [
                `${this._objectApiName}.${this._latitudeField}`,
                `${this._objectApiName}.${this._longitudeField}`
            ];
        }
    }

    @wire(getRecord, { recordId: '$recordId', fields: '$_fields' })
    wiredRecord({ error, data }) {
        if (error) {
            let message = 'Unknown error';
            if (Array.isArray(error.body)) {
                message = error.body.map(e => e.message).join(', ');
            } else if (typeof error.body.message === 'string') {
                message = error.body.message;
            }
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error loading coordinates',
                    message,
                    variant: 'error',
                })
            );
        } else if (data) {
            const lat = data.fields[this._latitudeField]?.value;
            const lng = data.fields[this._longitudeField]?.value;
            this.mapMarkers = (lat != null && lng != null)
                ? [{ location: { Latitude: lat, Longitude: lng } }]
                : [];
        }
    }
}