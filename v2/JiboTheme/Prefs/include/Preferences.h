@class PSSpecifier;

// PSCellType 常量（与 Preferences.framework 一致）
typedef enum {
    PSGroupCell = 0,
    PSLinkCell = 1,
    PSLinkListCell = 2,
    PSListItemCell = 3,
    PSTitleValueCell = 4,
    PSSliderCell = 5,
    PSSwitchCell = 6,
    PSStaticTextCell = 7,
    PSEditTextCell = 8,
    PSSegmentCell = 9,
    PSGiantIconCell = 10,
    PSGiantCell = 11,
    PSSecureEditTextCell = 12,
    PSButtonCell = 13,
    PSEditTextViewCell = 14,
} PSCellType;

@interface PSListController : UIViewController
@property (nonatomic, retain) NSArray *specifiers;
- (id)readPreferenceValue:(PSSpecifier *)spec;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)spec;
- (PSSpecifier *)specifierForID:(NSString *)identifier;
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)ip;
- (void)reloadSpecifiers;
- (void)reloadSpecifierID:(NSString *)identifier;
@end

@interface PSSpecifier : NSObject
@property (nonatomic, retain) NSString *name;
@property (nonatomic, retain) NSString *identifier;
@property (nonatomic, retain) id target;
@property (nonatomic, assign) SEL getter;
@property (nonatomic, assign) SEL setter;
+ (instancetype)preferenceSpecifierNamed:(NSString *)name
                                  target:(id)t
                                     set:(SEL)s
                                  getter:(SEL)g
                                  detail:(Class)detail
                                    cell:(NSInteger)cell
                                editText:(NSString *)edit;
+ (instancetype)groupSpecifierWithName:(NSString *)name;
+ (instancetype)emptyGroupSpecifier;
- (void)setProperty:(id)v forKey:(NSString *)k;
- (id)propertyForKey:(NSString *)k;
- (void)setButtonAction:(SEL)action;
@end

@interface PSTableCell : UITableViewCell
@end
