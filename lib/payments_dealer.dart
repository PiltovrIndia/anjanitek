import 'dart:convert';
import 'dart:io';

// import 'package:feather_icons_flutter/feather_icons_flutter.dart';
import 'package:anjanitek/modals/dealers.dart';
import 'package:anjanitek/modals/invoices.dart';
import 'package:anjanitek/modals/payments.dart';
import 'package:anjanitek/payments_dealer_create.dart';
import 'package:anjanitek/utils/app_header.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// import 'package:anjanitek/database_internal.dart';
import 'package:anjanitek/modals/users.dart';
// import 'package:anjanitek/profile_update.dart';
import 'package:anjanitek/utils/api_urls.dart';
import 'package:anjanitek/utils/progress.dart';
import 'package:anjanitek/utils/show_toast.dart';
import 'package:anjanitek/utils/divider.dart';
// import 'package:anjanitek/util/show_toast.dart';
import 'package:anjanitek/utils/constants.dart' as Constants;
import 'package:anjanitek/utils/utils.dart';
import 'package:anjanitek/verify.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// this is 
class PaymentsDealer extends StatefulWidget {
  
  
  @override
  _PaymentsDealerState createState() => _PaymentsDealerState();
}

class _PaymentsDealerState extends State<PaymentsDealer> with TickerProviderStateMixin {

  late AnimationController _controller;
  late AnimationController _controllerCards;
  static String name = '',
  id='', 
  accountName='',dealerId='',salesId='';
  static int isActive = 1;
  static String updateMsg = '';
  bool refreshCheckProgress = false;
  List<Payments> paymentsList = [];
  ScrollController? scrollController;
  
  int offset = 0;
  bool connectionStatus = true;
  
  bool anyOutstanding = true;
  double totalOutstanding = 0;
  String dueDate = '';
  int daysLeft = 0;
  // Use DateFormat to parse the dates to ensure accuracy
  DateFormat format = DateFormat("yyyy-MM-dd");

  
  // user object
  Payments? invoices ;

  TextEditingController mobileController = TextEditingController();
  // Create a FocusNode
  final FocusNode otpFocusNode = FocusNode();
  late SharedPreferences prefs;

  @override
  void initState() {
      
      // get reference to internal database
      getUsers();

      _controller = AnimationController(vsync: this,duration: const Duration(milliseconds: 1000),);
    _controller.forward();

    // CurvedAnimation(
    //         parent: _visible ? Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
    //           parent: AnimationController(vsync: this, duration: Duration(milliseconds: 500)),
    //           curve: Curves.easeIn, // Use Curves.easeIn for ease-in animation
    //         )) : Tween(begin: 1.0, end: 0.0).animate(CurvedAnimation(
    //           parent: AnimationController(vsync: this, duration: Duration(milliseconds: 500)),
    //           curve: Curves.easeIn,
    //         )),
    //       );
    _controllerCards = AnimationController(vsync: this,duration: const Duration(milliseconds: 500), );
    _controllerCards.forward();

    scrollController = new ScrollController()..addListener(_scrollListener);
    
    super.initState();
  }

   @override
    void dispose() {
      otpFocusNode.dispose(); // Dispose of the FocusNode
      _controllerCards.dispose();
      super.dispose();
    }

  
    // get user details
    void getUsers() async {
      // fetch from internal db
      // final dbHelper = DatabaseInternal.instance;
      // final allRows = await dbHelper.queryAllRows();
// print('users count ${allRows.length}');

 // no profile exists
        prefs = await SharedPreferences.getInstance();

        if(prefs.containsKey(Constants.name)){
          setState(() {
            
          name = prefs.get(Constants.name) as String;
          id = prefs.get(Constants.id) as String;
          isActive = prefs.get(Constants.isActive) as int;
          
            if(prefs.get(Constants.role) == Constants.dealer){

              dealerId = prefs.get(Constants.dealerId) as String;
              accountName = prefs.get(Constants.accountName) as String;
              salesId = prefs.get(Constants.salesId) as String;
            }
          });
        } 
        refreshUserPaymentsDealer(context);
    }

      // refresh the list
      Future<void> _refreshList() async {
        
        // Add your refresh logic here, e.g. fetching new data from a server
        await Future.delayed(const Duration(seconds: 2));
        paymentsList.clear();
        offset = 0;
        refreshUserPaymentsDealer(context);
      }


    // find the user
    void refreshUserPaymentsDealer(BuildContext context) async {

      if(await checkInternetConnectivity()){
        setState(() {
          refreshCheckProgress = true;
        });
        // var uuid = await DeviceUuid().getUUID();
        // query parameters    
        Map<String, String> queryParams = {
          
          };

        // API call
        // print("${APIUrls.amount}${APIUrls.pass}/U3/$id/$offset");
        var result = await get(Uri.parse(APIUrls.getUrl("${APIUrls.amount}${APIUrls.pass}/U3/$id/$offset", queryParams)), headers: {"Accept": "application/json"});
        // print(result.body);
        // Decode the JSON string into a Map using the jsonDecode function
        var jsonString = jsonDecode(result.body); 
        
        
        // convert jsonString to Map
        var jsonObject = jsonString as Map; 
        
        // check if the api returned success
        if(jsonObject['status'] == 200){
          
            // get the user data from jsonObject
            var invoicesData = jsonObject['data'] as List;
            // Map<String, dynamic> invoicesData = jsonObject['data'];

            if(invoicesData.isNotEmpty){
              // convert to list
              List<Payments> paymentsList1 = invoicesData.map<Payments>((json) => Payments.fromJson(json)).toList();
              paymentsList.addAll(paymentsList1);
              // print(paymentsList);
                // paymentsList.sort((a, b) => format.parse(a.paymentDate!).compareTo(format.parse(b.paymentDate!)));
              
              setState(() {
                // Get new user data
                // invoices = invoicesData.where((element) => false);
                // invoices.
                // double totalSum = paymentsList.fold(0.0, (double sum, Payments invoice) {
                //   return sum + (invoice.pending ?? 0.0);
                // });

                // DateTime? earliestExpiryDate = paymentsList
                //   .where((invoice) => invoice.expiryDate != null) // Filter out null expiry dates
                //   .map((invoice) => format.parse(invoice.expiryDate!)) // Parse string to DateTime
                //   .reduce((a, b) => a.isBefore(b) ? a : b); // Determine the earliest date
                  
                // // get the days left for expiry  
                // Duration duration = earliestExpiryDate.difference(DateTime.now());

                // // Output the earliest date in a friendly format, e.g., January 1, 2023
                // String formattedDate = DateFormat('MMMM d, yyyy').format(earliestExpiryDate);

                // totalOutstanding = totalSum;
                // dueDate = formattedDate;
                // daysLeft = duration.inDays;

                // indicate there is outstanding
                anyOutstanding = false;

                // hide the progress

                refreshCheckProgress = false;
                connectionStatus = true;
              }
            );

          }
          else {
            setState(() {
              anyOutstanding = false;
              refreshCheckProgress = false;
              connectionStatus = true;
            });
            
          }
          
        }
        else if(jsonObject['status'] == 201){
          // no data exists
          setState(() {
            // get the error message
            refreshCheckProgress = false;
            connectionStatus = true;
            showToast(context, 'No Payments done yet!',Constants.warning);
          });
          
        }
        else if(jsonObject['status'] == 404){
          // no data exists
          setState(() {
            // get the error message
            refreshCheckProgress = false;
            connectionStatus = true;
          });
          
        }
        else {

            setState(() {
              refreshCheckProgress = false;
              connectionStatus = true;
              showToast(context, 'Error, try again later!',Constants.error);
            });
        }
        
      }
      else {
        Future.delayed(const Duration(seconds: 5), () {
          refreshUserPaymentsDealer(context);
          
          // set the connection Status variable to false
          setState(() {
            connectionStatus = false;
          });
          
        });
      }
    }


  // detect scroll to end and load more items
  void _scrollListener(){
    if(scrollController!.position.pixels == scrollController!.position.maxScrollExtent){
      setState(() {
        // increment offset by 5
        if(paymentsList.length-20 == offset){
          offset = offset+20;
          // show up the loader
          startLoader();
        }
        else {
          //print('do nothing');
        }
      });

    }
  }


  // show the loader while loading more items
  void startLoader(){
    setState((){
      refreshCheckProgress = !refreshCheckProgress;
      refreshUserPaymentsDealer(context);
    });
  }


  @override
  Widget build(BuildContext context) {

    // get the selected theme
    // final themeChange = Provider.of<DarkThemeProvider>(context);
    // bool value = themeChange.darkTheme;
    // var theme = Theme.of(context);
    
    // Uri facebookUrl;
    return Scaffold(
      backgroundColor: Colors.white,
        body: 
        SafeArea(
           child:
         FadeTransition(opacity: _controller,
        child:
        
        Stack(
          
          children: [
            
              // FadeTransition(opacity: _controller,
              //   child:
              //   ScaleTransition(scale: CurvedAnimation(
              //                   parent: _controllerCards,
              //                   curve: Curves.ease, // Use Curves.easeIn for ease-in animation
              //                 ),alignment: Alignment.center,
              //     child:
                    
              //       Container(
              //         width: 350.0, // Replace with your desired size
              //         height: 350.0, // Replace with your desired size
              //         decoration: BoxDecoration(
              //           boxShadow: [
              //             BoxShadow(
              //               color: const Color(0xFFFF93F4).withOpacity(0.5),
              //               offset: const Offset(0.0, 0.0),
              //               blurRadius: 44.0,
              //               spreadRadius: 27.3,
              //             ),
              //           ],
              //           // border: Border.all(color: Colors.black, width: 2.0),
              //           shape: BoxShape.circle,
              //           color: const Color(0xFFFF93F4).withOpacity(0.0),
              //         ),
              //       ),
              //   )
              // ),



Container(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    child:
            Align(
              alignment: Alignment.topCenter,
              child:
                SafeArea(

                child: Container(
                    // margin: EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child:
                        Column(

                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.max,

                          children: <Widget>[

                            Column(
                            // child: CardRound(Palette.lightBackground, Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                // sizedBox(24),
                                // Image.asset('assets/anjani_title.webp', scale: 2,), 
                                AppHeader('Invoices', '', 1),
                                // sizedBox(16),
                                Text('Payments', style: GoogleFonts.montserrat(textStyle: Theme.of(context).textTheme.headlineSmall, fontWeight: FontWeight.bold), ),
                                // sizedBox(16),
                                Center(child: connectionStatus ? sizedBox(0) : Text('No network detected. Try again later!', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.red, fontWeight: FontWeight.bold)),),
                                
                              ],
                            
                            ),

                            sizedBox(8),

                            paymentsList.isNotEmpty ?
                            Expanded(
                              
                              child: RefreshIndicator(
                            onRefresh: _refreshList,
                            child: 
                              ListView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  controller: scrollController,
                                  scrollDirection: Axis.vertical,
                                  itemCount: paymentsList.length,
                                  itemBuilder: (context, index){
                                    
                                    return  FadeTransition(opacity: _controller,
                                          child:
                                          ScaleTransition(scale: CurvedAnimation(
                                                    parent: _controllerCards,
                                                    curve: Curves.ease, // Use Curves.easeIn for ease-in animation
                                                  ),alignment: Alignment.bottomCenter,
                                                  child:
                                                Container(
                                                      margin: const EdgeInsets.fromLTRB(8,8,8,8),
                                                      padding: const EdgeInsets.fromLTRB(16,16,16,8),
                                                      decoration: const BoxDecoration(
                                                        color: Colors.white,
                        //                                 gradient: LinearGradient(
                        //   colors: [Color(0xFFFFFFFF), Color.fromARGB(255, 225, 225, 225), Color(0xFFFFFFFF),],
                        //   // stops: [0, 1],
                        //   begin: AlignmentDirectional(0.94, -1),
                        //   end: AlignmentDirectional(-0.94, 1),
                        // ),
                                                        borderRadius: BorderRadius.all(Radius.circular(16)),
                                                        // border: Border.all(
                                                        //           color: Colors.black12, // Set the color of the border here
                                                        //           width: 1, // Set the width of the border here
                                                        //         ),
                                                        boxShadow: [
                                                          BoxShadow(
                                                            color: Colors.black12,
                                                            offset: Offset(0.0, 0.0),
                                                            blurRadius: 12.0,
                                                            spreadRadius: 0.3,
                                                          ),
                                                        ]
                                                      ),

                      //                                 Container(
                      // width: MediaQuery.sizeOf(context).width * 0.92,
                      // height: 190,
                      // decoration: BoxDecoration(
                      //   boxShadow: [
                      //     BoxShadow(
                      //       blurRadius: 6,
                      //       color: Color(0x4B1A1F24),
                      //       offset: Offset(
                      //         0.0,
                      //         2,
                      //       ),
                      //     )
                      //   ],
                      //   gradient: LinearGradient(
                      //     colors: [Color(0xFF00968A), Color(0xFFF2A384)],
                      //     stops: [0, 1],
                      //     begin: AlignmentDirectional(0.94, -1),
                      //     end: AlignmentDirectional(-0.94, 1),
                      //   ),
                      //   borderRadius: BorderRadius.circular(8),
                      // ),
                                          child: invoiceCard(index),
                                        )
                                    ));
                                  }),
                              )
                            )
                            : 
                            Expanded(
                              child: Center(
                                child: 
                                (!refreshCheckProgress && paymentsList.isEmpty) ? 
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    
                                    const Icon(PhosphorIconsRegular.currencyInr, color: Color(0xFFAAAAAA), size: 32, ),
                                    sizedBox(8),
                                    Text('No payments done yet!', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyLarge, color: Colors.black54, fontWeight: FontWeight.w500, fontSize: 14), ),
                                  ],
                                ) : (refreshCheckProgress && paymentsList.isEmpty) ? const AppProgress(height: 30, width: 30,) :
                                sizedBox(0)
                              )
                            ),
                            
                            // loader while fetching data
                            (refreshCheckProgress && paymentsList.isNotEmpty) ? const AppProgress(height: 30, width: 30,) : new SizedBox(height: 0,),
                            
                          
                            

sizedBox(24),
                          
                          ],
                        )
                  ),
                  ),
                  ),
                  ),
             
          Positioned(
            bottom: 16.0,
            left: 0,
            right: 0,
            child: Center(
              child: 
              ElevatedButton(
                  style: ButtonStyle(backgroundColor: WidgetStateProperty.all(const Color(0xFF048563))),
                  onPressed: () async {
                    final result = await Navigator.push(context, MaterialPageRoute(builder: (context) => PaymentsDealerCreate()));
                    
                    if (result != null && result is Payments) {
                      setState(() {
                        paymentsList.insert(0, result);
                      });
                    }
                    // Navigator.pushNamed(context, '/payments_dealer_create');
                  },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          
                          // selectedTagIds.length > 0 ?
                          // Row(
                          //   children: [
                          //     Text(selectedTagIds.length.toString(), style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black, fontWeight: FontWeight.w500), ),
                          //     SizedBox(width: 8.0),
                              
                          //   ],
                          // ) : sizedBox(0),
                          const Icon(PhosphorIconsRegular.scroll, color: Colors.white),
                          const SizedBox(width: 8.0),
                          Text('Upload Payment Details', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.white, fontWeight: FontWeight.w500), ),
                          
                          
                        ],
                      )
                    )
                )
              )
              
          ]  ),
              ),
              ),
              );
            
        // Container(
        //             padding: EdgeInsets.fromLTRB(8, 0, 8, 16),
        //             child:
        //     Align(
        //       alignment: Alignment.topCenter,
        //       child:
        //         SafeArea(

        //         child: Container(
        //             // margin: EdgeInsets.fromLTRB(16, 0, 16, 16),
        //             child:
        //                 Column(

        //                   mainAxisAlignment: MainAxisAlignment.start,
        //                   crossAxisAlignment: CrossAxisAlignment.start,
        //                   mainAxisSize: MainAxisSize.max,

        //                   children: <Widget>[

        //                     Column(
        //                     // child: CardRound(Palette.lightBackground, Column(
        //                       crossAxisAlignment: CrossAxisAlignment.stretch,
        //                       children: <Widget>[
        //                         // sizedBox(24),
        //                         // Image.asset('assets/anjani_title.webp', scale: 2,), 
        //                         AppHeader('Invoices', '', 1),
        //                         // sizedBox(16),
        //                         Text('Payments', style: GoogleFonts.montserrat(textStyle: Theme.of(context).textTheme.headlineSmall, fontWeight: FontWeight.bold), ),
        //                         // sizedBox(16),
        //                         Center(child: connectionStatus ? sizedBox(0) : Text('No network detected. Try again later!', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.red, fontWeight: FontWeight.bold)),),
                                
        //                         // sizedBox(8),
        //                         //  MaterialButton(
        //                         //     child: Text('Update profile'),
        //                         //     padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        //                         //     color: Palette.blue,
        //                         //     textColor: Palette.lightBackground,
        //                         //     splashColor: Color(0xFF008060),
        //                         //     // colorBrightness: Brightness.light,
        //                         //     elevation: 0,
        //                         //     highlightElevation: 2,
        //                         //     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        //                         //     onPressed: () => updatePaymentsDealer(context),
        //                         //   ),
                                


                                
        //                       ],
                            
        //                     ),

        //                     sizedBox(8),

        //                     paymentsList.isNotEmpty ?
        //                     Expanded(
                              
        //                       child: RefreshIndicator(
        //                     onRefresh: _refreshList,
        //                     child: 
        //                       ListView.builder(
        //                           physics: AlwaysScrollableScrollPhysics(),
        //                           controller: scrollController,
        //                           scrollDirection: Axis.vertical,
        //                           itemCount: paymentsList.length,
        //                           itemBuilder: (context, index){
                                    
        //                             return  FadeTransition(opacity: _controller,
        //                                   child:
        //                                   ScaleTransition(scale: CurvedAnimation(
        //                                             parent: _controllerCards,
        //                                             curve: Curves.ease, // Use Curves.easeIn for ease-in animation
        //                                           ),alignment: Alignment.bottomCenter,
        //                                           child:
        //                                         Container(
        //                                               margin: EdgeInsets.fromLTRB(8,8,8,8),
        //                                               padding: EdgeInsets.fromLTRB(16,16,16,8),
        //                                               decoration: BoxDecoration(
        //                                                 color: Colors.white,
        //                                                 borderRadius: const BorderRadius.all(Radius.circular(24)),
        //                                                 // border: Border.all(
        //                                                 //           color: Colors.black12, // Set the color of the border here
        //                                                 //           width: 1, // Set the width of the border here
        //                                                 //         ),
        //                                                 boxShadow: const [
        //                                                   BoxShadow(
        //                                                     color: Colors.black12,
        //                                                     offset: Offset(0.0, 0.0),
        //                                                     blurRadius: 12.0,
        //                                                     spreadRadius: 0.3,
        //                                                   ),
        //                                                 ]
        //                                               ),
        //                                   child: invoiceCard(index),
        //                                 )
        //                             ));
        //                           }),
        //                       )
        //                     )
        //                     : 
        //                     Expanded(
        //                       child: Center(
        //                         child: Column(
        //                           mainAxisAlignment: MainAxisAlignment.center,
        //                           children: [
        //                             Icon(PhosphorIconsRegular.currencyInr, color: Color(0xFFAAAAAA), size: 32, ),
        //                             sizedBox(8),
        //                             Text('No payments done yet!', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyLarge, color: Colors.black54, fontWeight: FontWeight.w500, fontSize: 14), ),
        //                           ],
        //                         )
        //                       )
        //                     ),
                            
        //                     // loader while fetching data
        //                     refreshCheckProgress? AppProgress(height: 30, width: 30,) : new SizedBox(height: 0,),
                            
                          
                            


                          
        //                   ],
        //                 )
        //           )
        //         ),
        //     )
        //     )
        // )
    // );
  }

  // Refresh profile
  // refreshPaymentsDealer(BuildContext context) async {

  //   //showToast(context, "Verifying your identity!");
  //   setState(() {updateMsg = 'Checking for updtes. Please wait...';});
    
    

  // }


// single feed card
Widget invoiceCard(int position){
  return InkWell(
    // onTap: () => openCircular(context, list[position]),
    // onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => CircularsAdmin())),
    child: Column(
    mainAxisAlignment: MainAxisAlignment.start,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      
      // sizedBox(8),

      // (paymentsList[position].status == Constants.NotPaid) ?
      // Container(
        
      //   padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      //   decoration: BoxDecoration(
      //           color: Colors.red.shade100,
      //           borderRadius: BorderRadius.circular(4),
      //         ),
      //       child: Text('Not Paid', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, fontWeight: FontWeight.w600, color: Color(0xFFF91616))),  
      //   )
      //   :
      // Container(
        
      //   padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      //   decoration: BoxDecoration(
      //           color: Colors.green.shade100,
      //           borderRadius: BorderRadius.circular(4),
      //         ),
      //       child: Text('Paid', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, fontWeight: FontWeight.w600, color: Color(0xFF008060))),  
      //   ),
      // Text(PaymentsList[position].circularType!.toUpperCase(), style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black54)),
      // sizedBox(8),
      // (paymentsList[position].invoiceNo != '-') ?
      (paymentsList[position].adminId!.length > 1) ?
      Text('Invoice No: ${paymentsList[position].invoiceNo!}', textAlign: TextAlign.start, style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black, ))
      // : sizedBox(0),
      : Row(children: [
              const Icon(PhosphorIconsFill.clock, size: 20, color: Colors.orange,),
              const SizedBox(width: 4,),
              Expanded(child: 
              Text('Pending with Finance team for verification', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black87)),
              )
              // Text('Pending for verification with Finance team', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black87)),
            ],),
      sizedBox(8),
      Row(
        children: [
          Text('₹ ${NumberFormat("#,##,##0.00", "en_IN").format(paymentsList[position].amount!)}', style: GoogleFonts.montserrat(textStyle: Theme.of(context).textTheme.bodyLarge, fontSize: 20, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
          const SizedBox(width: 4,),
          (paymentsList[position].adminId != '-') ? const Icon(PhosphorIconsFill.checkCircle, size: 24, color: Color(0xFF01B11C),) : 
          sizedBox(0)
            // Row(children: [
            //   const Icon(PhosphorIconsFill.clock, size: 24, color: Colors.grey,),
            //   const SizedBox(width: 4,),
            //   Text('Sent for verification', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.grey)),
            // ],)
          
          // Icon(PhosphorIconsFill.checkCircle, size: 24, color: Color(0xFF01B11C),),
          // SizedBox(width: 4,),
          // Text('${paymentsList[position].type}', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, fontWeight: FontWeight.w600, color: paymentsList[position].type == 'credit' ? Colors.green : Color(0xFFC41306))),  
        ],
      ),
      sizedBox(4),
      Text('${DateFormat('dd-MMM-yyyy', 'en_US').format(getDate(paymentsList[position].paymentDate!))}'.toUpperCase(), textAlign: TextAlign.center, style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black87, letterSpacing: 1.5, fontWeight: FontWeight.w500 )),
      // sizedBox(8),
      // Text('${paymentsList[position].invoiceNo}', textAlign: TextAlign.center, style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black54, )),
      

      sizedBox(4),
      divider(Colors.black12),
      sizedBox(4),
      // Text('Detail: ${paymentsList[position].transactionId!}' , style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: Colors.black54), overflow: TextOverflow.ellipsis, maxLines: 2, softWrap: true, ),

      Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
                // Text('Detail:' , style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black87), overflow: TextOverflow.ellipsis, maxLines: 4, softWrap: true, ),
                Expanded(child: 
                Text('${paymentsList[position].transactionId!}' , style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black54), overflow: TextOverflow.ellipsis, maxLines: 4, softWrap: true, ),
                )
          ]
        ),
      // sizedBox(4),
      // Text('Paid on: ${DateFormat('d-MMM-y', 'en_US').format(getDate(paymentsList[position].paymentDate!))}', textAlign: TextAlign.center, style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodyMedium, color: const Color(0xFF018D16), fontWeight: FontWeight.w500 )),
      (paymentsList[position].particular!.length == 1) ? sizedBox(0) :
      IconButton(
          icon: Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(PhosphorIconsRegular.paperclip, color: Colors.black54),
                const SizedBox(width: 4),
                Text(
                  'See attachment',
                  style: GoogleFonts.inter(
                    textStyle: Theme.of(context).textTheme.bodySmall,
                    color: Colors.black87,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 4,
                  softWrap: true,
                ),
              ],
            ),
          ),
          // icon: 
          // Row(
          //   children: [
          //     Icon(PhosphorIconsRegular.paperclip,),
          //     Text('View attachment' , style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black87), overflow: TextOverflow.ellipsis, maxLines: 4, softWrap: true, ),
          //   ],
          // ),
          onPressed: () async {
 
            if(paymentsList[position].particular!.endsWith('.pdf')){
              
              try {
                  if (!await launchUrl(Uri.parse('https://firebasestorage.googleapis.com/v0/b/anjanitek-communications.firebasestorage.app/o/receipt%2F'+paymentsList[position].particular!+'?alt=media'), mode: LaunchMode.externalApplication)) {
                    // print('Launched');
                  }
                  } catch (e) {
                  print('Error opening PDF: $e');
                }
              }
              else {
              
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (BuildContext context) {
                  return Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(16.0),
                    height: MediaQuery.of(context).size.height * 0.8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Receipt',
                          style: GoogleFonts.inter(
                            textStyle: Theme.of(context).textTheme.headlineSmall,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    const SizedBox(height: 16),
                    Expanded(
                    child: Center(
                        child: 
                          Image.network(
                              'https://firebasestorage.googleapis.com/v0/b/anjanitek-communications.firebasestorage.app/o/receipt%2F'+paymentsList[position].particular!+'?alt=media',
                              fit: BoxFit.fill,
                              // scale: 1.0,
                              width: MediaQuery.sizeOf(context).width,
                              errorBuilder: (context, error, stackTrace) {
                                return sizedBox(0);
                              },
                            ),
                          ),
                        )
                      ]
                    )
                  );
                },
              );
          };
          },
        ),
      
      sizedBox(4),
      
      
      // styledText(PaymentsList[0].description, Constants.linkifyBig, Constants.lightbg, 5),
      // sizedBox(16),
      
      
      // Row(
      //   children: [
      //     Icon(PhosphorIconsRegular.clock, size: 16, color: Colors.black54,),
      //     SizedBox(width: 4,),
      //     Text('${DateFormat('MMM dd, yyyy · hh:mm aa', 'en_US').format(getDate(paymentsList[position].expiryDate!))}', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.bodySmall, color: Colors.black54)),
      //     // Text( (PaymentsList[position].createdOn != 'just now') ? '${(getTimeDiff(now, getDate(PaymentsList[position].createdOn!)))} ago' : 'just now', style: GoogleFonts.inter(textStyle: Theme.of(context).textTheme.caption)),
      //   ],
      // ),
      // sizedBox(16),

      
    ],
        )
  );

}
  
  void openLink(String urlString) async {

    String message = 'Hello!'; // Replace this with your message

    Uri url = Uri.parse(urlString);
    
          // await canLaunchUrl(url).then((value) => {
          //   // print(value),
          //   launchUrl(url, mode: LaunchMode.externalNonBrowserApplication),
          // });
  }



}

// getting image
Map<String, bool> imageExistenceCache = {}; // A cache to store image existence results

