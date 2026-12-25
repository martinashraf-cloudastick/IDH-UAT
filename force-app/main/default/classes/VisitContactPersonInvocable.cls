public without sharing class VisitContactPersonInvocable {
    private static final String SELECT_AT_LEAST_ONE =
        'Select at least one contact person you met during this visit.';

    public class Request {
        @InvocableVariable(required = true label = 'Visit Id')
        public Id visitId;

        @InvocableVariable(label = 'Selected Contact Person Details')
        public List<Contact_Person_Detail__c> selectedContacts;
    }

    public class Response {
        @InvocableVariable(label = 'Success')
        public Boolean success;

        @InvocableVariable(label = 'Message')
        public String message;

        @InvocableVariable(label = 'Records Created')
        public Integer recordsCreated;
    }

    @InvocableMethod(
        label = 'Save Visit Contact Persons'
        description = 'Stores contact persons met on a visit from the questionnaire selection.'
    )
    public static List<Response> save(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null) {
            return responses;
        }

        for (Request request : requests) {
            responses.add(handle(request));
        }
        return responses;
    }

    private static Response handle(Request request) {
        Response response = new Response();
        response.success = false;
        response.recordsCreated = 0;

        if (request == null || request.visitId == null) {
            response.message = 'Visit Id is required.';
            return response;
        }

        Visit__c visit = [
            SELECT Id, Account__c
            FROM Visit__c
            WHERE Id = :request.visitId
            LIMIT 1
        ];

        if (visit.Account__c == null) {
            response.success = true;
            response.message = 'Visit has no account; contact persons were not required.';
            deleteExistingVisitContacts(request.visitId);
            return response;
        }

        Integer activeOnAccount = [
            SELECT COUNT()
            FROM Contact_Person_Detail__c
            WHERE Account__c = :visit.Account__c AND Active__c = TRUE
        ];

        List<Contact_Person_Detail__c> selected =
            request.selectedContacts != null ? request.selectedContacts : new List<Contact_Person_Detail__c>();

        if (activeOnAccount > 0 && selected.isEmpty()) {
            response.message = SELECT_AT_LEAST_ONE;
            return response;
        }

        if (activeOnAccount == 0) {
            deleteExistingVisitContacts(request.visitId);
            response.success = true;
            response.message = 'No contact persons configured for this account.';
            return response;
        }

        Set<Id> selectedIds = new Set<Id>();
        for (Contact_Person_Detail__c stub : selected) {
            if (stub != null && stub.Id != null) {
                selectedIds.add(stub.Id);
            }
        }

        if (selectedIds.isEmpty()) {
            response.message = SELECT_AT_LEAST_ONE;
            return response;
        }

        Map<Id, Contact_Person_Detail__c> detailsById = new Map<Id, Contact_Person_Detail__c>(
            [
                SELECT Id, Name, Contact_Person_Title__c, Contact_Person_Mobile__c, Account__c, Active__c
                FROM Contact_Person_Detail__c
                WHERE Id IN :selectedIds
            ]
        );

        for (Id detailId : selectedIds) {
            Contact_Person_Detail__c detail = detailsById.get(detailId);
            if (detail == null || detail.Account__c != visit.Account__c || detail.Active__c != true) {
                response.message = 'One or more selected contacts are invalid for this visit account.';
                return response;
            }
        }

        deleteExistingVisitContacts(request.visitId);

        List<Visit_Contact_Person__c> junctionRows = new List<Visit_Contact_Person__c>();
        for (Id detailId : selectedIds) {
            Contact_Person_Detail__c detail = detailsById.get(detailId);
            junctionRows.add(
                new Visit_Contact_Person__c(
                    Visit__c = visit.Id,
                    Contact_Person_Detail__c = detail.Id,
                    Contact_Person_Name__c = detail.Name,
                    Contact_Person_Title__c = detail.Contact_Person_Title__c,
                    Contact_Person_Mobile__c = detail.Contact_Person_Mobile__c
                )
            );
        }

        if (!junctionRows.isEmpty()) {
            insert junctionRows;
            response.recordsCreated = junctionRows.size();
        }

        response.success = true;
        response.message = 'Visit contact persons saved.';
        return response;
    }

    private static void deleteExistingVisitContacts(Id visitId) {
        List<Visit_Contact_Person__c> existing = [
            SELECT Id
            FROM Visit_Contact_Person__c
            WHERE Visit__c = :visitId
        ];
        if (!existing.isEmpty()) {
            delete existing;
        }
    }
}