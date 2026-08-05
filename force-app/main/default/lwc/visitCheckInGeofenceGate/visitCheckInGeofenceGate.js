import { LightningElement, api, track } from 'lwc';
import { FlowAttributeChangeEvent, FlowNavigationNextEvent } from 'lightning/flowSupport';
import { getLocationService } from 'lightning/mobileCapabilities';
import evaluateGeofence from '@salesforce/apex/VisitOtpController.evaluateGeofenceForCheckIn';

const MILES_TO_KM = 1.609344;

export default class VisitCheckInGeofenceGate extends LightningElement {
    @api visitId;
    @api geofenceAllowed = false;
    @api geofenceMessage = '';
    @api userLatitude;
    @api userLongitude;
    @api userAccuracy;
    @api distanceMi;

    @track isLoading = true;

    connectedCallback() {
        this.runGeofenceCheck();
    }

    async runGeofenceCheck() {
        this.isLoading = true;
        this.geofenceAllowed = false;
        this.geofenceMessage = '';

        try {
            const position = await this.getCurrentPosition();
            this.userLatitude = String(position.latitude);
            this.userLongitude = String(position.longitude);
            this.userAccuracy = String(position.accuracy);

            const result = await evaluateGeofence({
                visitId: this.visitId,
                userLatitude: position.latitude,
                userLongitude: position.longitude
            });

            this.geofenceAllowed = result.allowed === true;
            this.geofenceMessage = this.buildBlockedMessage(result);
            this.distanceMi = result.distanceMi != null ? String(result.distanceMi) : null;
        } catch (error) {
            this.geofenceAllowed = false;
            this.geofenceMessage =
                error?.body?.message ||
                error?.message ||
                'Unable to retrieve location. Please enable location services.';
        } finally {
            this.isLoading = false;
            this.publishOutputs();
            await Promise.resolve();
            this.dispatchEvent(new FlowNavigationNextEvent());
        }
    }

    buildBlockedMessage(result) {
        if (result?.allowed) {
            return result.message || '';
        }

        if (result?.message) {
            return result.message;
        }

        if (result?.distanceKm != null) {
            const radius = result.effectiveRadiusKm != null
                ? result.effectiveRadiusKm.toFixed(3)
                : '0.650';
            const distance = Number(result.distanceKm).toFixed(3);
            return `You are outside the allowed check-in radius (${radius} km). Current distance: ${distance} km.`;
        }

        if (result?.distanceMi != null) {
            const distance = (Number(result.distanceMi) * MILES_TO_KM).toFixed(3);
            return `You are outside the allowed check-in radius. Current distance: ${distance} km.`;
        }

        return 'You are outside the allowed check-in radius.';
    }

    async getCurrentPosition() {
        const mobilePosition = await this.tryMobileLocation();
        if (mobilePosition) {
            return mobilePosition;
        }
        return this.tryBrowserLocation();
    }

    async tryMobileLocation() {
        try {
            const locationService = getLocationService();
            if (!locationService?.isAvailable()) {
                return null;
            }

            const position = await locationService.getCurrentPosition({
                enableHighAccuracy: true
            });
            return {
                latitude: Number(position.coords.latitude),
                longitude: Number(position.coords.longitude),
                accuracy: Number(position.coords.accuracy)
            };
        } catch (error) {
            return null;
        }
    }

    tryBrowserLocation() {
        if (!navigator.geolocation) {
            throw new Error('Location is not available on this device.');
        }

        return new Promise((resolve, reject) => {
            navigator.geolocation.getCurrentPosition(
                (position) => {
                    resolve({
                        latitude: Number(position.coords.latitude),
                        longitude: Number(position.coords.longitude),
                        accuracy: Number(position.coords.accuracy)
                    });
                },
                (error) => reject(error),
                {
                    enableHighAccuracy: true,
                    timeout: 10000,
                    maximumAge: 0
                }
            );
        });
    }

    publishOutputs() {
        const outputs = {
            geofenceAllowed: this.geofenceAllowed,
            geofenceMessage: this.geofenceMessage,
            userLatitude: this.userLatitude,
            userLongitude: this.userLongitude,
            userAccuracy: this.userAccuracy,
            distanceMi: this.distanceMi
        };

        Object.entries(outputs).forEach(([name, value]) => {
            this.dispatchEvent(new FlowAttributeChangeEvent(name, value));
        });
    }
}
