/**
 * @description Tests for Core_PSA_ResourceRequest_Service and Opportunity trigger.
 */
@isTest
private class Core_PSA_ResourceRequest_ServiceTest {

    private static final String CLIENT_MANAGER_ROLE = 'Client Manager';
    private static final String STATUS_READY_TO_STAFF = 'Ready to Staff';

    @testSetup
    static void setupPsaHierarchy() {
        insert new pse__Region__c(Name = 'SCRUM7 Test Region');
        insert new pse__Practice__c(Name = 'SCRUM7 Test Practice');
        insert new pse__Grp__c(Name = 'SCRUM7 Test Group');
    }

    @isTest
    static void createClientManagerRequest_happyPath() {
        Opportunity opp = TestDataFactory.createServiceOpportunity(true);

        List<pse__Resource_Request__c> requests = queryResourceRequests(opp.Id);
        System.assertEquals(1, requests.size(), 'Expected one Resource Request');
        assertClientManagerRequest(requests[0], opp);
    }

    @isTest
    static void createClientManagerRequest_copiesHierarchyFromOpportunity() {
        pse__Region__c region = [SELECT Id FROM pse__Region__c LIMIT 1];
        pse__Practice__c practice = [SELECT Id FROM pse__Practice__c LIMIT 1];
        pse__Grp__c grp = [SELECT Id FROM pse__Grp__c LIMIT 1];

        Map<String, Object> overrides = new Map<String, Object>{
            'pse__Region__c' => region.Id,
            'pse__Practice__c' => practice.Id,
            'pse__Group__c' => grp.Id
        };
        Opportunity opp = TestDataFactory.createServiceOpportunities(1, overrides, true)[0];

        pse__Resource_Request__c rr = queryResourceRequests(opp.Id)[0];
        System.assertEquals(region.Id, rr.pse__Region__c);
        System.assertEquals(practice.Id, rr.pse__Practice__c);
        System.assertEquals(grp.Id, rr.pse__Group__c);
    }

    @isTest
    static void createClientManagerRequest_nullHierarchyOnOpportunity() {
        Opportunity opp = TestDataFactory.createServiceOpportunity(true);

        pse__Resource_Request__c rr = queryResourceRequests(opp.Id)[0];
        System.assertEquals(null, rr.pse__Region__c);
        System.assertEquals(null, rr.pse__Practice__c);
        System.assertEquals(null, rr.pse__Group__c);
    }

    @isTest
    static void createClientManagerRequest_notServiceOpportunity() {
        Account acc = TestDataFactory.createAccount(true);
        Opportunity opp = new Opportunity(
            Name = 'Non-Service Opp',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount = 10000,
            pse__Is_Services_Opportunity__c = false,
            Project_Start_Date__c = Date.today(),
            Project_End_Date__c = Date.today().addDays(90)
        );
        insert opp;

        System.assertEquals(0, queryResourceRequests(opp.Id).size());
    }

    @isTest
    static void createClientManagerRequest_missingProjectDates() {
        Account acc = TestDataFactory.createAccount(true);
        Opportunity opp = new Opportunity(
            Name = 'Invalid Service Opp',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount = 10000,
            pse__Is_Services_Opportunity__c = true
        );

        try {
            insert opp;
            System.assert(false, 'Expected DML exception for missing project dates');
        } catch (DmlException ex) {
            System.assert(ex.getMessage().contains('Project Start Date'), ex.getMessage());
        }
    }

    @isTest
    static void createClientManagerRequest_invalidDateRange() {
        Account acc = TestDataFactory.createAccount(true);
        Opportunity opp = new Opportunity(
            Name = 'Invalid Date Range Opp',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Amount = 10000,
            pse__Is_Services_Opportunity__c = true,
            Project_Start_Date__c = Date.today().addDays(90),
            Project_End_Date__c = Date.today()
        );

        try {
            insert opp;
            System.assert(false, 'Expected DML exception for invalid date range');
        } catch (DmlException ex) {
            System.assert(ex.getMessage().contains('Project Start Date'), ex.getMessage());
        }
    }

    @isTest
    static void createClientManagerRequest_skipsDuplicate() {
        Opportunity opp = TestDataFactory.createServiceOpportunity(true);
        System.assertEquals(1, queryResourceRequests(opp.Id).size());

        Test.startTest();
        Core_PSA_ResourceRequest_Service.createClientManagerRequests(
            new List<Opportunity>{ opp }
        );
        Test.stopTest();

        System.assertEquals(1, queryResourceRequests(opp.Id).size());
    }

    @isTest
    static void createClientManagerRequest_existingClientManagerRr() {
        Account acc = TestDataFactory.createAccount(true);
        Opportunity opp = new Opportunity(
            Name = 'Opp With Pre-existing RR',
            AccountId = acc.Id,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(90),
            Amount = 50000,
            pse__Is_Services_Opportunity__c = false,
            Project_Start_Date__c = Date.today(),
            Project_End_Date__c = Date.today().addDays(90)
        );
        insert opp;

        TestDataFactory.createResourceRequest(opp.Id, CLIENT_MANAGER_ROLE, true);
        Integer countBefore = queryResourceRequests(opp.Id).size();

        Opportunity serviceOpp = opp.clone(false, true, false, false);
        serviceOpp.pse__Is_Services_Opportunity__c = true;

        Test.startTest();
        Core_PSA_ResourceRequest_Service.createClientManagerRequests(
            new List<Opportunity>{ serviceOpp }
        );
        Test.stopTest();

        System.assertEquals(countBefore, queryResourceRequests(opp.Id).size());
    }

    @isTest
    static void createClientManagerRequest_bulk200() {
        List<Opportunity> opps = TestDataFactory.createServiceOpportunities(200, true);

        Set<Id> oppIds = new Map<Id, Opportunity>(opps).keySet();
        List<pse__Resource_Request__c> requests = [
            SELECT Id, pse__Opportunity__c
            FROM pse__Resource_Request__c
            WHERE pse__Opportunity__c IN :oppIds
              AND pse__Resource_Role__c = :CLIENT_MANAGER_ROLE
        ];
        System.assertEquals(200, requests.size());
    }

    @isTest
    static void filterServiceOpportunities_emptyInput() {
        Test.startTest();
        Core_PSA_ResourceRequest_Service.createClientManagerRequests(new List<Opportunity>());
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM pse__Resource_Request__c]);
    }

    private static List<pse__Resource_Request__c> queryResourceRequests(Id opportunityId) {
        return [
            SELECT Id, pse__Opportunity__c, pse__Resource_Role__c, pse__SOW_Hours__c,
                   pse__Start_Date__c, pse__End_Date__c, pse__Status__c,
                   pse__Region__c, pse__Practice__c, pse__Group__c
            FROM pse__Resource_Request__c
            WHERE pse__Opportunity__c = :opportunityId
              AND pse__Resource_Role__c = :CLIENT_MANAGER_ROLE
        ];
    }

    private static void assertClientManagerRequest(
        pse__Resource_Request__c rr,
        Opportunity opp
    ) {
        System.assertEquals(opp.Id, rr.pse__Opportunity__c);
        System.assertEquals(CLIENT_MANAGER_ROLE, rr.pse__Resource_Role__c);
        System.assertEquals(60, rr.pse__SOW_Hours__c);
        System.assertEquals(opp.Project_Start_Date__c, rr.pse__Start_Date__c);
        System.assertEquals(opp.Project_End_Date__c, rr.pse__End_Date__c);
        System.assertEquals(STATUS_READY_TO_STAFF, rr.pse__Status__c);
    }
}
