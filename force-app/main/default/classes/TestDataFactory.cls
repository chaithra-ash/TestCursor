/**
 * @description Centralized factory for creating test data with sensible defaults.
 *              All methods accept a doInsert flag for flexibility.
 *              Bulk methods create multiple records; single-record methods delegate to bulk.
 */
@isTest
public class TestDataFactory {

    // ─── Accounts ─────────────────────────────────────────────────────────

    public static List<Account> createAccounts(Integer count, Boolean doInsert) {
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            accounts.add(new Account(
                Name = 'Test Account ' + i,
                BillingCity = 'San Francisco',
                BillingState = 'CA',
                BillingCountry = 'USA',
                Industry = 'Technology',
                Type = 'Customer',
                AnnualRevenue = 1000000 + (i * 10000)
            ));
        }
        if (doInsert) insert accounts;
        return accounts;
    }

    public static Account createAccount(Boolean doInsert) {
        return createAccounts(1, doInsert)[0];
    }

    public static List<Account> createAccountsWithRevenue(Integer count, Decimal baseRevenue, Boolean doInsert) {
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            accounts.add(new Account(
                Name = 'Test Account ' + i,
                BillingCity = 'San Francisco',
                BillingState = 'CA',
                BillingCountry = 'USA',
                Industry = 'Technology',
                Type = 'Customer',
                Phone = '415-555-' + String.valueOf(1000 + i).leftPad(4, '0'),
                AnnualRevenue = baseRevenue + (i * 100000)
            ));
        }
        if (doInsert) insert accounts;
        return accounts;
    }

    // ─── Contacts ─────────────────────────────────────────────────────────

    public static List<Contact> createContacts(List<Account> accounts, Integer countPerAccount, Boolean doInsert) {
        List<Contact> contacts = new List<Contact>();
        Integer idx = 0;
        for (Account acc : accounts) {
            for (Integer i = 0; i < countPerAccount; i++) {
                contacts.add(new Contact(
                    FirstName = 'Test',
                    LastName = 'Contact ' + idx,
                    Email = 'test.contact' + idx + '@example.com',
                    AccountId = acc.Id
                ));
                idx++;
            }
        }
        if (doInsert) insert contacts;
        return contacts;
    }

    // ─── Opportunities ────────────────────────────────────────────────────

    public static List<Opportunity> createOpportunities(List<Account> accounts, Integer countPerAccount, Boolean doInsert) {
        List<Opportunity> opps = new List<Opportunity>();
        Integer idx = 0;
        for (Account acc : accounts) {
            for (Integer i = 0; i < countPerAccount; i++) {
                opps.add(new Opportunity(
                    Name = 'Test Opportunity ' + idx,
                    AccountId = acc.Id,
                    StageName = 'Prospecting',
                    CloseDate = Date.today().addDays(30),
                    Amount = 10000 + (idx * 1000)
                ));
                idx++;
            }
        }
        if (doInsert) insert opps;
        return opps;
    }

    public static Opportunity createServiceOpportunity(Boolean doInsert) {
        return createServiceOpportunities(1, doInsert)[0];
    }

    public static List<Opportunity> createServiceOpportunities(Integer count, Boolean doInsert) {
        return createServiceOpportunities(count, null, doInsert);
    }

    public static List<Opportunity> createServiceOpportunities(
        Integer count,
        Map<String, Object> fieldOverrides,
        Boolean doInsert
    ) {
        Account acc = createAccount(true);
        Date startDate = Date.today();
        Date endDate = startDate.addDays(90);
        List<Opportunity> opps = new List<Opportunity>();

        for (Integer i = 0; i < count; i++) {
            Opportunity opp = new Opportunity(
                Name = 'Service Opportunity ' + i,
                AccountId = acc.Id,
                StageName = 'Prospecting',
                CloseDate = endDate,
                Amount = 50000,
                pse__Is_Services_Opportunity__c = true,
                Project_Start_Date__c = startDate,
                Project_End_Date__c = endDate
            );
            if (fieldOverrides != null) {
                for (String fieldName : fieldOverrides.keySet()) {
                    opp.put(fieldName, fieldOverrides.get(fieldName));
                }
            }
            opps.add(opp);
        }
        if (doInsert) insert opps;
        return opps;
    }

    public static pse__Resource_Request__c createResourceRequest(
        Id opportunityId,
        String resourceRole,
        Boolean doInsert
    ) {
        pse__Resource_Request__c rr = new pse__Resource_Request__c(
            pse__Opportunity__c = opportunityId,
            pse__Resource_Role__c = resourceRole,
            pse__SOW_Hours__c = 60,
            pse__Start_Date__c = Date.today(),
            pse__End_Date__c = Date.today().addDays(30),
            pse__Status__c = 'Draft'
        );
        if (doInsert) insert rr;
        return rr;
    }

    // ─── Users ────────────────────────────────────────────────────────────

    public static User createUser(String profileName, Boolean doInsert) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String uniqueKey = String.valueOf(DateTime.now().getTime());

        User u = new User(
            FirstName = 'Test',
            LastName = 'User ' + uniqueKey,
            Email = 'testuser' + uniqueKey + '@example.com',
            Username = 'testuser' + uniqueKey + '@example.com.test',
            Alias = 'tuser',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        if (doInsert) insert u;
        return u;
    }

    // ─── Field Override Pattern ────────────────────────────────────────────

    public static Account createAccount(Map<String, Object> fieldOverrides, Boolean doInsert) {
        Account acc = new Account(
            Name = 'Test Account',
            Industry = 'Technology'
        );
        for (String fieldName : fieldOverrides.keySet()) {
            acc.put(fieldName, fieldOverrides.get(fieldName));
        }
        if (doInsert) insert acc;
        return acc;
    }
}