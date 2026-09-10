import { LightningElement, api } from 'lwc';
import { FlowAttributeChangeEvent, FlowNavigationNextEvent } from 'lightning/flowSupport';
import { getLocationService } from 'lightning/mobileCapabilities';

const NAVIGATION_DELAY_MS = 300;

export default class VisitCheckInGeofenceGate extends LightningElement {
    @api visitId;
    @api geofenceAllowed = false;
    @api geofenceMessage = '';
    @api userLatitude;
    @api userLongitude;
    @api userAccuracy;
    @api distanceMi;

    isLoading = true;

    connectedCallback() {
        this.captureLocationAndContinue();
    }

    async captureLocationAndContinue() {
        this.isLoading = true;
        this.userLatitude = null;
        this.userLongitude = null;
        this.userAccuracy = null;
        this.geofenceAllowed = false;
        this.geofenceMessage = '';
        this.distanceMi = null;

        try {
            const position = await this.getCurrentPosition();
            this.userLatitude = String(position.latitude);
            this.userLongitude = String(position.longitude);
            this.userAccuracy = String(position.accuracy);
        } catch (error) {
            // Leave coordinates blank; server-side geofence evaluation will block check-in.
        } finally {
            this.isLoading = false;
            this.publishLocationOutputs();
            await new Promise((resolve) => setTimeout(resolve, NAVIGATION_DELAY_MS));
            this.dispatchEvent(new FlowNavigationNextEvent());
        }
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

    publishLocationOutputs() {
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
