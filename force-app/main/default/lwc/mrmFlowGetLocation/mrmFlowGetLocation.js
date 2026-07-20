import { LightningElement, api } from 'lwc';
import { getLocationService } from 'lightning/mobileCapabilities';

export default class MrmFlowGetLocation extends LightningElement {

    // Internal component state
    @api userLongitude;
    @api userLatitude;
    @api userAccuracy;
    @api userLongitudeE6;
    @api userLatitudeE6;
    @api Error;
    @api ErrorTxt;

    myLocationService;
    currentLocation;
    requestInProgress = false;

    connectedCallback() {
        this.loadLocation();
    }

    async loadLocation() {
        this.requestInProgress = true;
        this.Error = false;
        this.ErrorTxt = '';

        const usedMobileService = await this.tryGetLocationFromMobileService();
        if (!usedMobileService) {
            await this.tryGetLocationFromBrowser();
        }

        this.requestInProgress = false;
    }

    async tryGetLocationFromMobileService() {
        try {
            this.myLocationService = getLocationService();
            if (!this.myLocationService || !this.myLocationService.isAvailable()) {
                return false;
            }

            const position = await this.myLocationService.getCurrentPosition({
                enableHighAccuracy: true
            });
            this.setLocation(position);
            return true;
        } catch (error) {
            return false;
        }
    }

    async tryGetLocationFromBrowser() {
        if (!navigator.geolocation) {
            this.setError('Location is not available on this device.');
            return;
        }

        try {
            const position = await new Promise((resolve, reject) => {
                navigator.geolocation.getCurrentPosition(resolve, reject, {
                    enableHighAccuracy: true,
                    timeout: 10000,
                    maximumAge: 0
                });
            });

            this.setLocation(position);
        } catch (error) {
            this.setError(error?.message || 'Unable to retrieve location.');
        }
    }

    setLocation(position) {
        const latitude = Number(position.coords.latitude);
        const longitude = Number(position.coords.longitude);
        const accuracy = Number(position.coords.accuracy);

        this.userLatitude = String(latitude);
        this.userLongitude = String(longitude);
        this.userAccuracy = String(accuracy);
        this.userLatitudeE6 = Math.round(latitude * 1000000);
        this.userLongitudeE6 = Math.round(longitude * 1000000);
        this.currentLocation = {
            latitude: this.userLatitude,
            longitude: this.userLongitude,
            accuracy: this.userAccuracy
        };
        this.Error = false;
        this.ErrorTxt = '';
    }

    setError(message) {
        this.Error = true;
        this.ErrorTxt = message;
        this.userAccuracy = null;
        this.userLatitudeE6 = null;
        this.userLongitudeE6 = null;
    }
}